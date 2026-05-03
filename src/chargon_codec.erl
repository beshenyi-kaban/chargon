%%% @doc Diameter base protocol codec (RFC 6733).
%%%
%%% Wire format of the message header (20 bytes):
%%%
%%%   0                   1                   2                   3
%%%   0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%  |    Version    |                 Message Length                |
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%  | command flags |                  Command Code                 |
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%  |                         Application-ID                        |
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%  |                      Hop-by-Hop Identifier                    |
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%  |                      End-to-End Identifier                    |
%%%  +-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
%%%
%%% AVPs are 4-byte aligned: any AVP whose data length is not a multiple
%%% of four is followed by zero-padding so the next AVP starts on a
%%% 4-byte boundary. The Length field of an AVP excludes that padding.
-module(chargon_codec).

-include("chargon.hrl").

-export([encode_message/1, decode_message/1]).
-export([encode_avp/1, decode_avps/1]).
-export([new_hop_id/0, new_end_id/0, new_session_id/1]).
-export([find_avp/2, find_avp/3, get_value/2]).

%%==============================================================================
%% Message
%%==============================================================================

%% @doc Encode a #diameter_msg{} into a binary suitable for the wire.
encode_message(#diameter_msg{header = H, avps = AVPs}) ->
    AVPBin = iolist_to_binary([encode_avp(A) || A <- AVPs]),
    %% Total length = 20 byte header + AVPs.
    Len = 20 + byte_size(AVPBin),
    #diameter_header{flags = F, cmd_code = Cmd, app_id = App,
                     hop_id = Hop, end_id = End} = H,
    <<?DIAMETER_VERSION:8, Len:24,
      F:8, Cmd:24,
      App:32,
      Hop:32,
      End:32,
      AVPBin/binary>>.

%% @doc Decode a wire binary into a #diameter_msg{}.
%% Returns {ok, Msg, Rest} or {error, Reason}.
decode_message(<<?DIAMETER_VERSION:8, Len:24,
                 F:8, Cmd:24,
                 App:32,
                 Hop:32,
                 End:32,
                 Body/binary>> = Bin)
  when byte_size(Bin) >= Len ->
    BodyLen = Len - 20,
    <<AvpBin:BodyLen/binary, Rest/binary>> = Body,
    case decode_avps(AvpBin) of
        {ok, AVPs} ->
            H = #diameter_header{msg_length = Len, flags = F, cmd_code = Cmd,
                                 app_id = App, hop_id = Hop, end_id = End},
            {ok, #diameter_msg{header = H, avps = AVPs}, Rest};
        Err ->
            Err
    end;
decode_message(_) ->
    {error, short_message}.

%%==============================================================================
%% AVP encoding
%%==============================================================================

%% @doc Encode a single AVP. Vendor-Id is included iff the V-bit is set.
%% Output is padded to a 4-byte boundary; the Length header field carries
%% the unpadded length (RFC 6733 §4.1).
encode_avp(#avp{code = Code, flags = Flags, vendor_id = V, data = Data}) ->
    Body = encode_avp_data(Data),
    HasVendor = (Flags band ?AVP_FLAG_VENDOR) =/= 0,
    HdrLen = case HasVendor of
        true  -> 12;
        false -> 8
    end,
    Len = HdrLen + byte_size(Body),
    Pad = pad_bytes(Len),
    Hdr = case HasVendor of
        true  -> <<Code:32, Flags:8, Len:24, V:32>>;
        false -> <<Code:32, Flags:8, Len:24>>
    end,
    <<Hdr/binary, Body/binary, 0:(Pad*8)>>.

encode_avp_data(B) when is_binary(B) -> B;
encode_avp_data(L) when is_list(L) ->
    %% Grouped AVP - recursively encode children.
    iolist_to_binary([encode_avp(A) || A <- L]).

%% Pad so that (Len + Pad) is a multiple of 4.
pad_bytes(Len) ->
    case Len rem 4 of
        0 -> 0;
        R -> 4 - R
    end.

%%==============================================================================
%% AVP decoding
%%==============================================================================

%% @doc Decode a sequence of AVPs from a binary.
decode_avps(Bin) ->
    decode_avps(Bin, []).

decode_avps(<<>>, Acc) ->
    {ok, lists:reverse(Acc)};
decode_avps(Bin, Acc) when byte_size(Bin) < 8 ->
    %% Trailing padding bytes from outer container; tolerate.
    {ok, lists:reverse(Acc)};
decode_avps(<<Code:32, Flags:8, Len:24, Rest/binary>>, Acc) ->
    HasVendor = (Flags band ?AVP_FLAG_VENDOR) =/= 0,
    {V, DataLen, Rest1} = case HasVendor of
        true ->
            <<Vendor:32, R1/binary>> = Rest,
            {Vendor, Len - 12, R1};
        false ->
            {0, Len - 8, Rest}
    end,
    Pad = pad_bytes(Len),
    case Rest1 of
        <<Data:DataLen/binary, _Padding:Pad/binary, Rest2/binary>> ->
            AVP = #avp{code = Code, flags = Flags, vendor_id = V, data = Data},
            decode_avps(Rest2, [maybe_decode_grouped(AVP) | Acc]);
        _ ->
            {error, {malformed_avp, Code, Len}}
    end.

%% Heuristic: if a known grouped AVP code is seen, recursively decode its
%% children. The dictionary tells us which codes are grouped.
maybe_decode_grouped(#avp{code = Code, data = Data} = A) when is_binary(Data) ->
    case chargon_dict:is_grouped(Code) of
        true ->
            case decode_avps(Data) of
                {ok, Children} -> A#avp{data = Children};
                _ -> A
            end;
        false ->
            A
    end.

%%==============================================================================
%% Identifiers
%%==============================================================================

%% @doc Generate a Hop-by-Hop identifier. Per RFC 6733 §3 the value should
%% be unique to the local peer for the lifetime of the request.
new_hop_id() ->
    erlang:unique_integer([positive]) band 16#FFFFFFFF.

%% @doc Generate an End-to-End identifier. Per RFC 6733 §3 the high 12
%% bits should be the low 12 bits of current time in seconds, with the
%% remaining 20 bits randomly seeded at boot.
new_end_id() ->
    Now = erlang:system_time(second),
    High = Now band 16#FFF,
    Low  = rand:uniform(16#FFFFF),
    (High bsl 20) bor Low.

%% @doc Build a Session-Id per RFC 6733 §8.8:
%%   <DiameterIdentity>;<high 32 bits>;<low 32 bits>[;<optional value>]
new_session_id(OriginHost) when is_binary(OriginHost) ->
    {Mega, Sec, Micro} = erlang:timestamp(),
    Hi = Mega * 1000000 + Sec,
    Lo = Micro,
    Opt = integer_to_binary(rand:uniform(16#FFFFFFFF)),
    iolist_to_binary([OriginHost, $;, integer_to_binary(Hi), $;,
                      integer_to_binary(Lo), $;, Opt]).

%%==============================================================================
%% AVP lookup helpers
%%==============================================================================

find_avp(Code, AVPs) ->
    find_avp(Code, ?VENDOR_NONE, AVPs).

find_avp(Code, Vendor, AVPs) ->
    case lists:keyfind(Code, #avp.code, AVPs) of
        #avp{vendor_id = Vendor} = A -> {ok, A};
        #avp{} -> not_found;
        false  -> not_found
    end.

%% @doc Convenience: extract the decoded value of an AVP, given its
%% dictionary-known type.
get_value(Code, AVPs) ->
    case find_avp(Code, AVPs) of
        {ok, #avp{data = D}} ->
            case chargon_dict:type_of(Code) of
                'OctetString' -> D;
                'UTF8String'  -> D;
                'Unsigned32'  -> <<I:32>> = D, I;
                'Unsigned64'  -> <<I:64>> = D, I;
                'Integer32'   -> <<I:32/signed>> = D, I;
                'Enumerated'  -> <<I:32>> = D, I;
                'Grouped'     -> D;
                _             -> D
            end;
        not_found -> undefined
    end.

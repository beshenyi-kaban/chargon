%%% @doc Diameter peer state machine.
%%%
%%% Implements the connection-side peer FSM from RFC 6733 §5.6 with the
%%% subset of states needed for an OCS client:
%%%
%%%   closed -> wait_cea -> open -> [wait_dpa] -> closed
%%%
%%% Capabilities exchange (CER/CEA) is performed once on connect; the
%%% device watchdog runs continuously while in `open' (RFC 3539).
%%%
%%% Each peer is owned by a `chargon_peer_sup' worker. Application
%%% messages (CCR/CCA) are sent through the peer with `send/2'.
-module(chargon_peer).
-behaviour(gen_statem).

-include("chargon.hrl").

-export([start_link/1, send/2, stop/1]).
-export([init/1, callback_mode/0, terminate/3]).
-export([closed/3, wait_cea/3, open/3, wait_dpa/3]).

-record(d, {
    peer_host    :: binary(),
    peer_realm   :: binary(),
    sock         :: gen_tcp:socket() | undefined,
    addr         :: inet:hostname(),
    port         :: inet:port_number(),
    inbound = <<>> :: binary(),
    pending = #{} :: #{non_neg_integer() => pid()},
    origin_host  :: binary(),
    origin_realm :: binary(),
    tw           :: pos_integer()
}).

callback_mode() -> state_functions.

start_link(Opts) ->
    gen_statem:start_link(?MODULE, Opts, []).

send(Pid, Msg) ->
    gen_statem:call(Pid, {send, Msg}).

stop(Pid) ->
    gen_statem:call(Pid, stop).

init(Opts) ->
    Host = proplists:get_value(host, Opts),
    Port = proplists:get_value(port, Opts, 3868),
    PeerHost = proplists:get_value(peer_host, Opts),
    PeerRealm = proplists:get_value(peer_realm, Opts),
    {ok, OH} = application:get_env(chargon, origin_host),
    {ok, OR} = application:get_env(chargon, origin_realm),
    {ok, Tw} = application:get_env(chargon, watchdog_tw_ms),
    D = #d{peer_host = PeerHost, peer_realm = PeerRealm,
           addr = Host, port = Port,
           origin_host = OH, origin_realm = OR, tw = Tw},
    {ok, closed, D, [{next_event, internal, connect}]}.

%%==============================================================================
%% closed
%%==============================================================================

closed(internal, connect, D) ->
    case gen_tcp:connect(D#d.addr, D#d.port,
                         [binary, {active, true}, {packet, 0}], 5000) of
        {ok, Sock} ->
            CER = build_cer(D),
            ok = gen_tcp:send(Sock, chargon_codec:encode_message(CER)),
            {next_state, wait_cea, D#d{sock = Sock},
             [{state_timeout, 10000, cea_timeout}]};
        {error, _} ->
            {next_state, closed, D, [{state_timeout, 5000, reconnect}]}
    end;
closed(state_timeout, reconnect, D) ->
    {keep_state, D, [{next_event, internal, connect}]};
closed({call, From}, _Msg, D) ->
    {keep_state, D, [{reply, From, {error, not_connected}}]}.

%%==============================================================================
%% wait_cea
%%==============================================================================

wait_cea(info, {tcp, _Sock, Bin}, D0) ->
    D1 = D0#d{inbound = <<(D0#d.inbound)/binary, Bin/binary>>},
    case chargon_codec:decode_message(D1#d.inbound) of
        {ok, #diameter_msg{header = #diameter_header{cmd_code = ?CMD_CER,
                                                     flags = F}} = Msg, Rest}
                when (F band ?FLAG_REQUEST) =:= 0 ->
            %% Got a CEA. Validate result-code.
            case validate_cea(Msg) of
                ok ->
                    chargon_watchdog:start(self(), D1#d.tw),
                    {next_state, open, D1#d{inbound = Rest}};
                {error, _R} ->
                    gen_tcp:close(D1#d.sock),
                    {next_state, closed, D1#d{sock = undefined,
                                              inbound = <<>>},
                     [{state_timeout, 30000, reconnect}]}
            end;
        _ ->
            {keep_state, D1}
    end;
wait_cea(state_timeout, cea_timeout, D) ->
    catch gen_tcp:close(D#d.sock),
    {next_state, closed, D#d{sock = undefined, inbound = <<>>},
     [{state_timeout, 5000, reconnect}]};
wait_cea(info, {tcp_closed, _}, D) ->
    {next_state, closed, D#d{sock = undefined, inbound = <<>>},
     [{state_timeout, 5000, reconnect}]}.

%%==============================================================================
%% open
%%==============================================================================

open({call, From}, {send, Msg0}, D) ->
    Hop = chargon_codec:new_hop_id(),
    Msg = set_hop_id(Msg0, Hop),
    case gen_tcp:send(D#d.sock, chargon_codec:encode_message(Msg)) of
        ok ->
            Pending = (D#d.pending)#{Hop => From},
            {keep_state, D#d{pending = Pending}};
        {error, Reason} ->
            {keep_state, D, [{reply, From, {error, Reason}}]}
    end;
open(info, {tcp, _Sock, Bin}, D0) ->
    D = D0#d{inbound = <<(D0#d.inbound)/binary, Bin/binary>>},
    {keep_state, drain(D)};
open(info, watchdog, D) ->
    DWR = build_dwr(D),
    gen_tcp:send(D#d.sock, chargon_codec:encode_message(DWR)),
    {keep_state, D};
open(info, {tcp_closed, _}, D) ->
    {next_state, closed, D#d{sock = undefined, inbound = <<>>},
     [{state_timeout, 5000, reconnect}]};
open({call, From}, stop, D) ->
    DPR = build_dpr(D),
    gen_tcp:send(D#d.sock, chargon_codec:encode_message(DPR)),
    {next_state, wait_dpa, D, [{reply, From, ok},
                               {state_timeout, 3000, dpa_timeout}]}.

%%==============================================================================
%% wait_dpa
%%==============================================================================

wait_dpa(info, {tcp, _Sock, _Bin}, D) ->
    catch gen_tcp:close(D#d.sock),
    {next_state, closed, D#d{sock = undefined, inbound = <<>>}};
wait_dpa(state_timeout, dpa_timeout, D) ->
    catch gen_tcp:close(D#d.sock),
    {next_state, closed, D#d{sock = undefined, inbound = <<>>}};
wait_dpa(info, {tcp_closed, _}, D) ->
    {next_state, closed, D#d{sock = undefined, inbound = <<>>}}.

terminate(_R, _S, #d{sock = undefined}) -> ok;
terminate(_R, _S, #d{sock = Sock}) -> catch gen_tcp:close(Sock), ok.

%%==============================================================================
%% Internal
%%==============================================================================

drain(#d{inbound = Bin, pending = Pending} = D) ->
    case chargon_codec:decode_message(Bin) of
        {ok, Msg, Rest} ->
            Pending2 = dispatch(Msg, Pending, D),
            drain(D#d{inbound = Rest, pending = Pending2});
        _ ->
            D
    end.

dispatch(#diameter_msg{header = H} = Msg, Pending, _D) ->
    case H#diameter_header.flags band ?FLAG_REQUEST of
        0 ->
            %% Answer message: deliver to caller waiting on this Hop-by-Hop.
            case maps:take(H#diameter_header.hop_id, Pending) of
                {From, P2} ->
                    gen_statem:reply(From, {ok, Msg}),
                    P2;
                error ->
                    Pending
            end;
        _ ->
            %% Server-initiated: ASR / RAR. For now, ignore.
            Pending
    end.

set_hop_id(#diameter_msg{header = H} = M, Hop) ->
    M#diameter_msg{header = H#diameter_header{hop_id = Hop}}.

%%-- CER ----------------------------------------------------------------------

build_cer(D) ->
    AVPs = [
        avp(?AVP_ORIGIN_HOST,         D#d.origin_host),
        avp(?AVP_ORIGIN_REALM,        D#d.origin_realm),
        avp(?AVP_HOST_IP_ADDRESS,     <<0,1, 127,0,0,1>>),  %% Address fmt
        avp(?AVP_VENDOR_ID,           u32(?VENDOR_3GPP)),
        avp(?AVP_PRODUCT_NAME,        <<"chargon">>),
        avp(?AVP_AUTH_APPLICATION_ID, u32(?APP_ID_CC))
    ],
    H = #diameter_header{flags = ?FLAG_REQUEST, cmd_code = ?CMD_CER,
                         app_id = ?APP_ID_BASE,
                         hop_id = chargon_codec:new_hop_id(),
                         end_id = chargon_codec:new_end_id()},
    #diameter_msg{header = H, avps = AVPs}.

build_dwr(D) ->
    AVPs = [
        avp(?AVP_ORIGIN_HOST,  D#d.origin_host),
        avp(?AVP_ORIGIN_REALM, D#d.origin_realm)
    ],
    H = #diameter_header{flags = ?FLAG_REQUEST, cmd_code = ?CMD_DWR,
                         app_id = ?APP_ID_BASE,
                         hop_id = chargon_codec:new_hop_id(),
                         end_id = chargon_codec:new_end_id()},
    #diameter_msg{header = H, avps = AVPs}.

build_dpr(D) ->
    AVPs = [
        avp(?AVP_ORIGIN_HOST,  D#d.origin_host),
        avp(?AVP_ORIGIN_REALM, D#d.origin_realm),
        %% Disconnect-Cause (273) - 0 = REBOOTING
        avp(273, u32(0))
    ],
    H = #diameter_header{flags = ?FLAG_REQUEST, cmd_code = ?CMD_DPR,
                         app_id = ?APP_ID_BASE,
                         hop_id = chargon_codec:new_hop_id(),
                         end_id = chargon_codec:new_end_id()},
    #diameter_msg{header = H, avps = AVPs}.

validate_cea(#diameter_msg{avps = AVPs}) ->
    case chargon_codec:get_value(?AVP_RESULT_CODE, AVPs) of
        ?RC_SUCCESS -> ok;
        Other       -> {error, {result_code, Other}}
    end.

avp(Code, Data) ->
    #avp{code = Code, flags = ?AVP_FLAG_MANDATORY, data = Data}.

u32(I) -> <<I:32>>.

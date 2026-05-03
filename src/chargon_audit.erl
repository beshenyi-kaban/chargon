%%% @doc Audit log writer.
%%%
%%% Writes one line per CCA decision to a daily-rotated file. Format is a
%%% pipe-separated record:
%%%
%%%   ts|session|sub|ccr_type|requested|granted|used|result_code|peer
%%%
%%% Lines are line-buffered; on crash, at most one in-flight record is lost.
-module(chargon_audit).
-behaviour(gen_server).

-export([start_link/0, open/0, log/1, close/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3]).

-record(s, {fd :: file:io_device() | undefined,
            day :: calendar:date() | undefined,
            dir :: string()}).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

open() ->
    gen_server:call(?MODULE, open).

close() ->
    gen_server:call(?MODULE, close).

%% @doc Append a record. Map keys: session, sub, ccr_type, requested,
%% granted, used, result_code, peer.
log(Rec) when is_map(Rec) ->
    gen_server:cast(?MODULE, {log, Rec}).

init([]) ->
    {ok, Dir} = application:get_env(chargon, audit_dir),
    {ok, #s{dir = Dir}}.

handle_call(open, _From, S) ->
    {reply, ok, ensure_open(S)};
handle_call(close, _From, #s{fd = Fd} = S) ->
    case Fd of undefined -> ok; _ -> file:close(Fd) end,
    {reply, ok, S#s{fd = undefined}}.

handle_cast({log, Rec}, S0) ->
    S = ensure_open(S0),
    Line = format(Rec),
    file:write(S#s.fd, Line),
    {noreply, S}.

handle_info(_, S) -> {noreply, S}.
terminate(_, #s{fd = undefined}) -> ok;
terminate(_, #s{fd = Fd}) -> file:close(Fd).
code_change(_, S, _) -> {ok, S}.

%%==============================================================================
%% Internal
%%==============================================================================

ensure_open(#s{dir = Dir, day = Day, fd = Fd} = S) ->
    {Today, _} = calendar:local_time(),
    case Today of
        Day when Fd =/= undefined ->
            S;
        _ ->
            case Fd of undefined -> ok; _ -> file:close(Fd) end,
            File = filename:join(Dir, file_name(Today)),
            ok = filelib:ensure_dir(File),
            {ok, NewFd} = file:open(File, [append, raw, delayed_write]),
            S#s{fd = NewFd, day = Today}
    end.

file_name({Y, M, D}) ->
    lists:flatten(io_lib:format("audit-~4..0B~2..0B~2..0B.log", [Y, M, D])).

format(R) ->
    Ts = erlang:system_time(millisecond),
    Fields = [
        integer_to_binary(Ts),
        maps:get(session, R, <<>>),
        maps:get(sub, R, <<>>),
        atom_to_binary(maps:get(ccr_type, R, unknown), utf8),
        integer_to_binary(maps:get(requested, R, 0)),
        integer_to_binary(maps:get(granted, R, 0)),
        integer_to_binary(maps:get(used, R, 0)),
        integer_to_binary(maps:get(result_code, R, 0)),
        maps:get(peer, R, <<>>)
    ],
    iolist_to_binary([lists:join($|, Fields), $\n]).

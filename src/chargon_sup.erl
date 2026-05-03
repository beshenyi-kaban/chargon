%%% @doc Top-level supervisor.
%%%
%%% Children:
%%%   - chargon_balance      (gen_server, ETS owner for balance)
%%%   - chargon_router       (gen_server, peer routing table)
%%%   - chargon_audit        (gen_server, audit log writer)
%%%   - chargon_peer_sup     (simple_one_for_one, peer FSMs)
%%%   - chargon_session_sup  (simple_one_for_one, session FSMs)
%%%
%%% Restart strategy: one_for_one. Each child is independent; the balance
%%% store can recover from its disk snapshot, so peer/session crashes do
%%% not need to take it down.
-module(chargon_sup).
-behaviour(supervisor).

-export([start_link/0]).
-export([init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    Flags = #{strategy => one_for_one,
              intensity => 10,
              period => 60},
    Children = [
        #{id => chargon_balance,
          start => {chargon_balance, start_link, []},
          restart => permanent, shutdown => 5000, type => worker},
        #{id => chargon_router,
          start => {chargon_router, start_link, []},
          restart => permanent, shutdown => 5000, type => worker},
        #{id => chargon_audit,
          start => {chargon_audit, start_link, []},
          restart => permanent, shutdown => 5000, type => worker},
        #{id => chargon_peer_sup,
          start => {chargon_peer_sup, start_link, []},
          restart => permanent, shutdown => infinity, type => supervisor},
        #{id => chargon_session_sup,
          start => {chargon_session_sup, start_link, []},
          restart => permanent, shutdown => infinity, type => supervisor}
    ],
    {ok, {Flags, Children}}.

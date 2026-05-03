%%% @doc Peer supervisor (simple_one_for_one).
-module(chargon_peer_sup).
-behaviour(supervisor).

-export([start_link/0, start_peer/1]).
-export([init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

start_peer(Opts) ->
    supervisor:start_child(?MODULE, [Opts]).

init([]) ->
    Flags = #{strategy => simple_one_for_one,
              intensity => 5,
              period => 60},
    Child = #{id => peer,
              start => {chargon_peer, start_link, []},
              restart => transient,
              shutdown => 5000,
              type => worker},
    {ok, {Flags, [Child]}}.

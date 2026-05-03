%%% @doc Credit-Control session supervisor.
-module(chargon_session_sup).
-behaviour(supervisor).

-export([start_link/0, start_session/1]).
-export([init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

start_session(Opts) ->
    supervisor:start_child(?MODULE, [Opts]).

init([]) ->
    Flags = #{strategy => simple_one_for_one,
              intensity => 20,
              period => 60},
    Child = #{id => session,
              start => {chargon_session, start_link, []},
              restart => temporary,
              shutdown => 2000,
              type => worker},
    {ok, {Flags, [Child]}}.

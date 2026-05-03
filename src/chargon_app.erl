%%% @doc Application callback module.
-module(chargon_app).
-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    case chargon_sup:start_link() of
        {ok, Pid} ->
            ok = chargon_audit:open(),
            {ok, Pid};
        Other ->
            Other
    end.

stop(_State) ->
    %% audit log is closed by its own terminate/2 callback
    ok.

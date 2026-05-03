%%% @doc Subscriber balance store.
%%%
%%% Holds the available unit balance for each subscriber. Backed by a
%%% public ETS table for read concurrency; writes go through the gen_server
%%% so there is a single writer and no races.
%%%
%%% Units are abstract: for time-based services they represent seconds,
%%% for volume-based services they represent octets. The same balance
%%% pool can be drawn against by multiple service categories - the rating
%%% engine is responsible for converting requested service units into
%%% balance units before reservation.
-module(chargon_balance).
-behaviour(gen_server).

-export([start_link/0]).
-export([reserve/2, reserve/3, commit/2, refund/2, balance/1, top_up/2]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3]).

-define(TAB, chargon_balance_tab).

-record(bal, {sub_id :: binary(), units = 0 :: integer(),
              reserved = 0 :: integer(), updated_at :: integer()}).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

%%==============================================================================
%% API
%%==============================================================================

%% @doc Reserve `Units' units against subscriber `Sub'. Returns the granted
%% amount, which is min(Requested, Available). Atomic w.r.t. concurrent
%% reservations on the same subscriber.
-spec reserve(binary(), non_neg_integer()) -> {ok, integer()} | {error, term()}.
reserve(Sub, Units) ->
    reserve(Sub, Units, #{}).

reserve(Sub, Units, Opts) ->
    gen_server:call(?MODULE, {reserve, Sub, Units, Opts}).

%% @doc Commit a previously reserved amount, deducting it from the available
%% balance. Used = actual consumption reported by the client (may be less
%% than the reservation).
-spec commit(binary(), non_neg_integer()) -> ok | {error, term()}.
commit(Sub, Used) ->
    gen_server:call(?MODULE, {commit, Sub, Used}).

%% @doc Refund a previously reserved but unused amount.
refund(Sub, Units) ->
    gen_server:call(?MODULE, {refund, Sub, Units}).

%% @doc Read available (unreserved) balance. Lock-free fast path via ETS.
balance(Sub) ->
    case ets:lookup(?TAB, Sub) of
        [#bal{units = U, reserved = R}] -> {ok, U - R};
        [] -> {error, not_found}
    end.

%% @doc Top-up: increase the subscriber's available balance.
top_up(Sub, Units) when Units >= 0 ->
    gen_server:call(?MODULE, {top_up, Sub, Units}).

%%==============================================================================
%% gen_server
%%==============================================================================

init([]) ->
    ets:new(?TAB, [named_table, public, {keypos, #bal.sub_id},
                   {read_concurrency, true}, {write_concurrency, true}]),
    {ok, #{}}.

handle_call({reserve, Sub, Req, _Opts}, _From, S) ->
    Now = erlang:system_time(second),
    Granted = case ets:lookup(?TAB, Sub) of
        [] ->
            0;
        [#bal{units = U, reserved = R} = B] ->
            Avail = U - R,
            G = min(Req, Avail),
            ets:insert(?TAB, B#bal{reserved = R + G, updated_at = Now}),
            G
    end,
    {reply, {ok, Granted}, S};

handle_call({commit, Sub, Used}, _From, S) ->
    Now = erlang:system_time(second),
    case ets:lookup(?TAB, Sub) of
        [#bal{units = U, reserved = R} = B] ->
            %% Used must not exceed the reservation. Clamp defensively.
            U2 = U - min(Used, R),
            R2 = max(0, R - Used),
            ets:insert(?TAB, B#bal{units = U2, reserved = R2, updated_at = Now}),
            {reply, ok, S};
        [] ->
            {reply, {error, not_found}, S}
    end;

handle_call({refund, Sub, Units}, _From, S) ->
    case ets:lookup(?TAB, Sub) of
        [#bal{reserved = R} = B] ->
            ets:insert(?TAB, B#bal{reserved = max(0, R - Units)}),
            {reply, ok, S};
        [] ->
            {reply, {error, not_found}, S}
    end;

handle_call({top_up, Sub, Units}, _From, S) ->
    Now = erlang:system_time(second),
    B = case ets:lookup(?TAB, Sub) of
        [Existing] -> Existing;
        []          -> #bal{sub_id = Sub}
    end,
    ets:insert(?TAB, B#bal{units = B#bal.units + Units, updated_at = Now}),
    {reply, ok, S}.

handle_cast(_, S) -> {noreply, S}.
handle_info(_, S) -> {noreply, S}.
terminate(_, _) -> ok.
code_change(_, S, _) -> {ok, S}.

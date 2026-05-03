%%% @doc Rating engine.
%%%
%%% Translates a Requested-Service-Unit (volume, time, or money) into a
%%% balance reservation. Rating tariffs are looked up by Rating-Group and
%%% optionally Service-Identifier. Tariffs may be time-of-day dependent.
%%%
%%% Tariff record:
%%%   {RatingGroup, ServiceId, UnitType, RatePerUnit, Currency}
%%%
%%% UnitType is one of: time | total_octets | input_octets | output_octets | money.
%%% RatePerUnit is in fractional currency units (e.g. cents per second).
-module(chargon_rating).

-include("chargon.hrl").

-export([load_tariffs/1, rate/3, convert_used/2]).
-export([apply_discount/2]).

-define(TARIFF_TAB, chargon_tariffs).

%% @doc Initialise the in-memory tariff table from a proplist.
load_tariffs(Tariffs) when is_list(Tariffs) ->
    case ets:info(?TARIFF_TAB) of
        undefined ->
            ets:new(?TARIFF_TAB, [named_table, public, set,
                                  {read_concurrency, true}]);
        _ -> ok
    end,
    ets:delete_all_objects(?TARIFF_TAB),
    [ets:insert(?TARIFF_TAB, T) || T <- Tariffs],
    ok.

%% @doc Rate a Requested-Service-Unit against the subscriber's tariff. The
%% returned tuple is {GrantedUnits, ReservationCost}: GrantedUnits is the
%% amount in the same UnitType as the request, ReservationCost is the
%% balance amount to reserve.
rate(RatingGroup, ServiceId, RequestedUnits) ->
    case lookup_tariff(RatingGroup, ServiceId) of
        {ok, {_, _, _UnitType, RatePerUnit, _Cur}} ->
            %% Reservation cost = units * rate. We use floats here because
            %% RatePerUnit may be fractional (e.g. 0.001 EUR/sec).
            Cost = RequestedUnits * RatePerUnit,
            {ok, RequestedUnits, round(Cost)};
        not_found ->
            {error, no_tariff}
    end.

%% @doc Convert the Used-Service-Unit reported by the client back into a
%% balance amount, for commit. Mirrors `rate/3'.
convert_used(Tariff, UsedUnits) ->
    {_, _, _, RatePerUnit, _} = Tariff,
    round(UsedUnits * RatePerUnit).

%% @doc Apply a percentage discount (0..100) to a cost. Returns the
%% discounted cost, rounded down.
apply_discount(Cost, 0)    -> Cost;
apply_discount(Cost, Pct) when Pct > 0, Pct =< 100 ->
    %% Cost is in fractional currency units; rounding bias must favour
    %% the operator (i.e. round half away from zero).
    trunc(Cost * (100 - Pct) / 100).

%%==============================================================================
%% Internal
%%==============================================================================

lookup_tariff(RG, SI) ->
    %% Try (RG, SI) first, then (RG, undefined) as fallback.
    case ets:lookup(?TARIFF_TAB, {RG, SI}) of
        [T] -> {ok, T};
        [] ->
            case ets:lookup(?TARIFF_TAB, {RG, undefined}) of
                [T] -> {ok, T};
                []  -> not_found
            end
    end.

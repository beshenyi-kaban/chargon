%%% @doc Static AVP dictionary (subset).
%%%
%%% Maps AVP codes to (name, type, is-grouped) tuples. Only the codes used
%%% by chargon_codec/chargon_session are listed; unknown codes fall back
%%% to OctetString and are passed through transparently.
-module(chargon_dict).

-include("chargon.hrl").

-export([type_of/1, name_of/1, is_grouped/1]).

-spec type_of(non_neg_integer()) -> atom().
type_of(?AVP_SESSION_ID)             -> 'UTF8String';
type_of(?AVP_ORIGIN_HOST)            -> 'OctetString';   %% DiameterIdentity
type_of(?AVP_ORIGIN_REALM)           -> 'OctetString';
type_of(?AVP_DESTINATION_HOST)       -> 'OctetString';
type_of(?AVP_DESTINATION_REALM)      -> 'OctetString';
type_of(?AVP_RESULT_CODE)            -> 'Unsigned32';
type_of(?AVP_AUTH_APPLICATION_ID)    -> 'Unsigned32';
type_of(?AVP_USER_NAME)              -> 'UTF8String';
type_of(?AVP_VENDOR_ID)              -> 'Unsigned32';
type_of(?AVP_PRODUCT_NAME)           -> 'UTF8String';
type_of(?AVP_FIRMWARE_REVISION)      -> 'Unsigned32';
type_of(?AVP_HOST_IP_ADDRESS)        -> 'OctetString';   %% Address (RFC 3588 §4.3.1)
type_of(?AVP_SUPPORTED_VENDOR_ID)    -> 'Unsigned32';
type_of(?AVP_CC_REQUEST_TYPE)        -> 'Enumerated';
type_of(?AVP_CC_REQUEST_NUMBER)      -> 'Unsigned32';
type_of(?AVP_GRANTED_SERVICE_UNIT)   -> 'Grouped';
type_of(?AVP_REQUESTED_SERVICE_UNIT) -> 'Grouped';
type_of(?AVP_USED_SERVICE_UNIT)      -> 'Grouped';
type_of(?AVP_CC_TIME)                -> 'Unsigned32';
type_of(?AVP_CC_INPUT_OCTETS)        -> 'Unsigned64';
type_of(?AVP_CC_OUTPUT_OCTETS)       -> 'Unsigned64';
type_of(?AVP_CC_TOTAL_OCTETS)        -> 'Unsigned64';
type_of(?AVP_CC_MONEY)               -> 'Grouped';
type_of(?AVP_MULTIPLE_SVC_CC)        -> 'Grouped';
type_of(?AVP_RATING_GROUP)           -> 'Unsigned32';
type_of(?AVP_SERVICE_IDENTIFIER)     -> 'Unsigned32';
type_of(?AVP_SUBSCRIPTION_ID)        -> 'Grouped';
type_of(?AVP_SUBSCRIPTION_ID_DATA)   -> 'UTF8String';
type_of(?AVP_SUBSCRIPTION_ID_TYPE)   -> 'Enumerated';
type_of(?AVP_VALIDITY_TIME)          -> 'Unsigned32';
type_of(_)                           -> 'OctetString'.

-spec name_of(non_neg_integer()) -> atom().
name_of(?AVP_SESSION_ID)             -> 'Session-Id';
name_of(?AVP_ORIGIN_HOST)            -> 'Origin-Host';
name_of(?AVP_ORIGIN_REALM)           -> 'Origin-Realm';
name_of(?AVP_DESTINATION_HOST)       -> 'Destination-Host';
name_of(?AVP_DESTINATION_REALM)      -> 'Destination-Realm';
name_of(?AVP_RESULT_CODE)            -> 'Result-Code';
name_of(?AVP_CC_REQUEST_TYPE)        -> 'CC-Request-Type';
name_of(?AVP_CC_REQUEST_NUMBER)      -> 'CC-Request-Number';
name_of(?AVP_GRANTED_SERVICE_UNIT)   -> 'Granted-Service-Unit';
name_of(?AVP_USED_SERVICE_UNIT)      -> 'Used-Service-Unit';
name_of(?AVP_REQUESTED_SERVICE_UNIT) -> 'Requested-Service-Unit';
name_of(?AVP_MULTIPLE_SVC_CC)        -> 'Multiple-Services-Credit-Control';
name_of(?AVP_SUBSCRIPTION_ID)        -> 'Subscription-Id';
name_of(?AVP_SUBSCRIPTION_ID_DATA)   -> 'Subscription-Id-Data';
name_of(?AVP_SUBSCRIPTION_ID_TYPE)   -> 'Subscription-Id-Type';
name_of(?AVP_RATING_GROUP)           -> 'Rating-Group';
name_of(?AVP_SERVICE_IDENTIFIER)     -> 'Service-Identifier';
name_of(?AVP_VALIDITY_TIME)          -> 'Validity-Time';
name_of(Code)                         -> {unknown, Code}.

-spec is_grouped(non_neg_integer()) -> boolean().
is_grouped(?AVP_GRANTED_SERVICE_UNIT)   -> true;
is_grouped(?AVP_REQUESTED_SERVICE_UNIT) -> true;
is_grouped(?AVP_USED_SERVICE_UNIT)      -> true;
is_grouped(?AVP_MULTIPLE_SVC_CC)        -> true;
is_grouped(?AVP_SUBSCRIPTION_ID)        -> true;
is_grouped(?AVP_CC_MONEY)               -> true;
is_grouped(_)                            -> false.

%%% chargon.hrl - shared records, macros, command/AVP codes.
%%%
%%% Diameter base protocol constants are defined in RFC 6733 §3 and §4.
%%% 3GPP-specific Application-Ids and AVP codes follow 3GPP TS 32.299.

-ifndef(CHARGON_HRL).
-define(CHARGON_HRL, true).

%% Diameter version (RFC 6733 §3) - always 1 in this revision.
-define(DIAMETER_VERSION, 1).

%% Application Ids
-define(APP_ID_BASE,         0).
-define(APP_ID_CC,           4).            %% Diameter Credit-Control (RFC 4006)
-define(APP_ID_3GPP_GY,      4).            %% Gy reuses CC application id

%% Vendor Ids
-define(VENDOR_3GPP, 10415).
-define(VENDOR_NONE,     0).

%% Command codes (base + CC)
-define(CMD_CER,  257).
-define(CMD_DWR,  280).
-define(CMD_DPR,  282).
-define(CMD_CCR,  272).
-define(CMD_ASR,  274).
-define(CMD_RAR,  258).

%% Diameter header flags (one byte). RFC 6733 §3.
-define(FLAG_REQUEST,      16#80).
-define(FLAG_PROXIABLE,    16#40).
-define(FLAG_ERROR,        16#20).
-define(FLAG_RETRANSMIT,   16#10).

%% AVP flags
-define(AVP_FLAG_VENDOR,   16#80).
-define(AVP_FLAG_MANDATORY,16#40).
-define(AVP_FLAG_PROTECTED,16#20).

%% Common base AVP codes
-define(AVP_SESSION_ID,             263).
-define(AVP_ORIGIN_HOST,            264).
-define(AVP_ORIGIN_REALM,           296).
-define(AVP_DESTINATION_HOST,       293).
-define(AVP_DESTINATION_REALM,      283).
-define(AVP_RESULT_CODE,            268).
-define(AVP_AUTH_APPLICATION_ID,    258).
-define(AVP_USER_NAME,                1).
-define(AVP_VENDOR_ID,              266).
-define(AVP_PRODUCT_NAME,           269).
-define(AVP_FIRMWARE_REVISION,      267).
-define(AVP_HOST_IP_ADDRESS,        257).
-define(AVP_SUPPORTED_VENDOR_ID,    265).

%% Credit-Control AVP codes
-define(AVP_CC_REQUEST_TYPE,        416).
-define(AVP_CC_REQUEST_NUMBER,      415).
-define(AVP_GRANTED_SERVICE_UNIT,   431).
-define(AVP_REQUESTED_SERVICE_UNIT, 437).
-define(AVP_USED_SERVICE_UNIT,      446).
-define(AVP_CC_TIME,                420).
-define(AVP_CC_INPUT_OCTETS,        412).
-define(AVP_CC_OUTPUT_OCTETS,       414).
-define(AVP_CC_TOTAL_OCTETS,        421).
-define(AVP_CC_MONEY,               413).
-define(AVP_MULTIPLE_SVC_CC,        456).
-define(AVP_RATING_GROUP,           432).
-define(AVP_SERVICE_IDENTIFIER,     439).
-define(AVP_SUBSCRIPTION_ID,        443).
-define(AVP_SUBSCRIPTION_ID_DATA,   444).
-define(AVP_SUBSCRIPTION_ID_TYPE,   450).
-define(AVP_VALIDITY_TIME,          448).

%% Result-Code values (RFC 6733 §7.1).
-define(RC_SUCCESS,                2001).
-define(RC_LIMITED_SUCCESS,        2002).
-define(RC_CC_END_USER_SVC_DENIED, 4010).
-define(RC_CC_CREDIT_LIMIT_REACHED,4012).
-define(RC_USER_UNKNOWN,           5030).
-define(RC_RATING_FAILED,          5031).
-define(RC_AUTH_REJECT,            4001).
-define(RC_INVALID_AVP_VALUE,      5004).
-define(RC_MISSING_AVP,            5005).

%% CC-Request-Type values
-define(CCR_INITIAL,    1).
-define(CCR_UPDATE,     2).
-define(CCR_TERMINATE,  3).
-define(CCR_EVENT,      4).

-record(diameter_header, {
    version    = ?DIAMETER_VERSION :: 0..255,
    msg_length = 0      :: non_neg_integer(),
    flags      = 0      :: 0..255,
    cmd_code   = 0      :: non_neg_integer(),
    app_id     = 0      :: non_neg_integer(),
    hop_id     = 0      :: non_neg_integer(),
    end_id     = 0      :: non_neg_integer()
}).

-record(avp, {
    code      = 0       :: non_neg_integer(),
    flags     = 0       :: 0..255,
    vendor_id = 0       :: non_neg_integer(),
    data      = <<>>    :: binary() | [#avp{}]
}).

-record(diameter_msg, {
    header :: #diameter_header{},
    avps   = [] :: [#avp{}]
}).

%% Active Gy session state.
-record(cc_session, {
    session_id       :: binary(),
    subscriber_id    :: binary(),
    realm            :: binary(),
    origin_host      :: binary(),
    request_number   = 0 :: non_neg_integer(),
    granted_units    = 0 :: integer(),
    used_units       = 0 :: integer(),
    rating_group     :: integer() | undefined,
    service_id       :: integer() | undefined,
    started_at       :: integer(),
    last_update_at   :: integer(),
    validity_time    :: integer() | undefined
}).

-endif.

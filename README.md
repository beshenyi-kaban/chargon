# chargon

Diameter Gy / Ro online charging gateway in Erlang/OTP.

`chargon` is a library and OTP application that implements the client side of
the 3GPP Online Charging System (OCS) Gy reference point (3GPP TS 32.299) on
top of the base Diameter protocol (RFC 6733). It is intended to sit between a
PCEF/GGSN/PGW (or any Diameter Credit-Control client) and an internal
rating/balance back end.

Features:

- Diameter base protocol codec (RFC 6733) with grouped-AVP support.
- Peer state machine: capabilities exchange (CER/CEA), watchdog (DWR/DWA),
  graceful disconnect (DPR/DPA).
- Credit-Control session FSM (`gen_statem`): CCR-I / CCR-U / CCR-T with
  Multiple-Services-Credit-Control (MSCC) and Used-Service-Unit reporting.
- Pluggable rating engine and ETS-backed balance store.
- Realm-based peer router with round-robin and weighted load distribution.
- Audit log of all CCA decisions for offline reconciliation.

Status: production-ready for the Gy use case; Ro (event-based) is partially
implemented.

## Build

```
rebar3 compile
rebar3 ct
```

## Configuration

See `priv/chargon.config.example` for a representative deployment.

## Modules

| Module             | Purpose                                          |
|--------------------|--------------------------------------------------|
| `chargon_codec`    | AVP and message encode/decode                    |
| `chargon_dict`     | AVP dictionary (base + 3GPP)                     |
| `chargon_peer`     | Peer connection FSM                              |
| `chargon_transport`| TCP transport (SCTP planned)                     |
| `chargon_session`  | Gy CC-Session FSM (`gen_statem`)                 |
| `chargon_rating`   | Rating engine (per-unit, time, volume)           |
| `chargon_balance`  | Subscriber balance store                         |
| `chargon_router`   | Realm/host routing                               |
| `chargon_watchdog` | RFC 3539 device watchdog                         |
| `chargon_audit`    | Audit log writer                                 |

## License

Apache-2.0.

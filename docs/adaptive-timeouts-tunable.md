# Task: make the adaptive-timeout first-attempt budget configurable

`s3_use_adaptive_timeouts` is a good idea implemented as a compile-time constant. The first attempt of
every S3 request gets **200 ms to produce the first byte**, and there is no way to change that number —
only to switch the whole mechanism off. For anything behind an inter-continental hop the budget is
missed routinely, so the fast retry fires on requests that were going to succeed, and the only remedy
today is to lose the fast retry entirely.

This task adds a setting. It does not change any default.

Code references are to `master` as of 2026-09-06; the behaviour was measured on 26.8.2.7.

## Why

A public dataset collection is served from a Cloudflare R2 bucket whose location is `ENAM`, read by
ClickHouse instances anywhere. The objects are not cached at the edge, so every read reaches North
America. Measured over 600 objects **from the bucket's own region** (`cf-ray … -IAD`), time to first
byte was:

| p50 | p90 | p99 | max | over 200 ms |
|---|---|---|---|---|
| 83 ms | 170 ms | 345 ms | 498 ms | **6.2 %** |

So one request in sixteen already exceeds the first-attempt budget without leaving the continent. A
reader in Europe or Asia adds a transcontinental round trip to that whole distribution and misses it
most of the time; each miss costs 200 ms of dead time plus a duplicate request. We had to set
`use_adaptive_timeouts = false` on the published disks, which is the wrong trade — we would rather keep
the fast retry and raise the threshold to something appropriate for the distance.

## What the code does today

`src/IO/ConnectionTimeouts.cpp`, `class TimeoutsForFirstAttempt` — everything below is `static constexpr`:

```cpp
static constexpr Poco::Timestamp::TimeDiff first_byte_ms[known_methods_count][2] =
{
    /* GET */ {200, 200}, /* POST */ {200, 200}, /* DELETE */ {200, 200},
    /* PUT */ {200, 200}, /* HEAD */ {200, 200}, /* PATCH */ {200, 200},
};

static constexpr Poco::Timestamp::TimeDiff rest_bytes_ms[known_methods_count][2] =
{
    /* GET */ {500, 500},   /* POST */ {1000, 30000}, /* DELETE */ {1000, 10000},
    /* PUT */ {1000, 3000}, /* HEAD */ {500, 500},    /* PATCH */ {1000, 10000},
};

static constexpr auto CONNECT_TIMEOUT_FOR_FIRST_ATTEMPT_MS = 500;
static constexpr auto CONNECT_TIMEOUT_FOR_N_ATTEMPT_MS = 3000;
```

Index `[0]` is the send timeout, `[1]` the receive timeout (`getSendReceiveTimeout` returns them as that
pair). `first_byte_ms` is used while waiting for the response to start, `rest_bytes_ms` for the body.

They are applied in `ConnectionTimeouts::getAdaptiveTimeouts(method, first_attempt, first_byte)`, which
returns `*this` unchanged when `!first_attempt`, and otherwise lowers the timeouts through

```cpp
Poco::Timespan ConnectionTimeouts::saturate(Poco::Timespan timespan, Poco::Timespan limit)
{
    if (limit.totalMicroseconds() == 0) return timespan;
    return (timespan > limit) ? limit : timespan;
}
```

`saturate` is `min`, which is why raising `request_timeout_ms` has no effect on the first attempt: the
constant always wins.

Two callers:

- `src/IO/S3/PocoHTTPClient.cpp`, `PocoHTTPClient::getTimeouts` — returns `timeouts` unchanged if
  `s3_use_adaptive_timeouts` is false, else calls `getAdaptiveTimeouts`.
- `src/IO/AzureBlobStorage/PocoHTTPClient.cpp` — the same shape, gated on `use_adaptive_timeouts`.

Note for whoever writes the documentation: the description of `s3_use_adaptive_timeouts` says "first two
attempts are made with low send and receive timeouts", but the code says
`bool first_attempt = ch_attempt == 1 && sdk_attempt == 1;` — it is the first attempt only. Worth fixing
in the same change.

## The plumbing to mirror

`use_adaptive_timeouts` already travels from configuration to the client, and a new setting should
follow exactly the same path — that is what makes it work in a `config.d` disk definition, in an inline
`disk(...)` function, and per endpoint under `<s3><endpoint>`:

1. `src/IO/S3Defines.h` — `inline static constexpr bool DEFAULT_USE_ADAPTIVE_TIMEOUTS = true;`
2. `src/IO/S3AuthSettings.cpp` — declared in the `CLIENT_SETTINGS` macro block (despite the file name,
   that block holds the client/timeout settings, which is why `connect_timeout_ms` and
   `request_timeout_ms` are disk-level keys):
   `DECLARE(Bool, use_adaptive_timeouts, S3::DEFAULT_USE_ADAPTIVE_TIMEOUTS, "", 0)`
3. `src/Disks/DiskObjectStorage/ObjectStorages/S3/diskSettings.cpp:184` —
   `client_configuration.s3_use_adaptive_timeouts = auth_settings[S3AuthSetting::use_adaptive_timeouts];`
   (alongside `connectTimeoutMs` and `requestTimeoutMs` at lines 169–170)
4. `src/IO/S3/PocoHTTPClient.h` — field on `PocoHTTPClientConfiguration` and on `PocoHTTPClient`
5. `src/Core/Settings.cpp:643` — the user-level mirror `s3_use_adaptive_timeouts`, for the `s3` table
   function; new user-level settings also need an entry in `src/Core/SettingsChangesHistory.cpp`

## Proposed change

Start with the one number that matters and keep the surface small:

- **`first_byte_timeout_ms`** (disk/auth setting) and **`s3_first_byte_timeout_ms`** (user-level mirror),
  default `200`, i.e. `S3::DEFAULT_ADAPTIVE_FIRST_BYTE_TIMEOUT_MS` in `S3Defines.h`. `0` means "leave it
  to the configured `request_timeout_ms`", which is the same as switching adaptive timeouts off for the
  first-byte phase only.

Because `first_byte_ms` is uniform across methods, one scalar replaces the whole table without losing
anything. The value must be carried on `ConnectionTimeouts` (a new member, defaulted to 200 ms, with a
`withAdaptiveFirstByteTimeout` builder in `APPLY_FOR_ALL_CONNECTION_TIMEOUT_MEMBERS`) rather than read
from a global, because `ConnectionTimeouts` is shared with replica, Keeper and generic HTTP paths that
must not be affected. `TimeoutsForFirstAttempt::getSendReceiveTimeout` then takes the value instead of
indexing the constant table when `first_byte` is true.

Keep `saturate` as it is. A value larger than the configured `request_timeout_ms` should still be capped
by it — that is existing, sensible behaviour, and it also means the new setting can only ever be used to
*raise* the first-attempt budget up to the real timeout, never past it.

Optional, only if it falls out cleanly; do not let it hold up the above:

- `connect_timeout_first_attempt_ms` for `CONNECT_TIMEOUT_FOR_FIRST_ATTEMPT_MS` (500 ms). Less urgent
  for CDN-fronted endpoints, where the connection terminates at a nearby PoP — we measure 2 ms connect
  and 12 ms TLS from the same machine that sees 83 ms to first byte — but a direct cross-region S3
  endpoint has no such help.
- Leaving `rest_bytes_ms` alone. It is per-method and its values are a different kind of judgement
  (throughput, not latency); exposing it invites a twelve-setting API for no demonstrated need.

Do the Azure side in the same shape or leave it explicitly out of scope — the two clients duplicate this
logic and should not drift.

## How to verify

The metric already exists and is labelled by attempt, so no new instrumentation is needed:

```sql
SELECT labels, value
FROM system.histogram_metrics
WHERE metric = 'disk_s3_first_byte_microseconds' AND value > 0;
-- labels: {'http_method':'GET','attempt':'1'|'2'|'N','le':...}
```

`PocoHTTPClient::getFirstByteLatencyType` classifies attempts as 1, 2 or N, and every retry also logs
`Retrying S3 request to: … aws sdk attempt: … clickhouse attempt: …` at `debug`. `S3ReadRequestAttempts`
and `S3WriteRequestAttempts` in `system.events` give the totals.

A test wants an endpoint that is slow to first byte and fast afterwards. Options, in order of
preference: a mock/proxy that delays the response headers by a fixed amount (the integration suite
already has S3 proxy fixtures); otherwise `tc netem delay` in an integration test.

The assertion is straightforward: with a 300 ms first-byte delay and the default 200 ms budget, every
request records an `attempt=2` sample; with `first_byte_timeout_ms = 1000` and everything else equal,
all samples are `attempt=1` and the request count against the endpoint drops by the retry factor.

## Not in scope

Two other things about this code path are worth knowing but belong elsewhere: the plain_rewritable
metadata lock held across object-storage I/O (see `plain-rewritable-commit-lock.md` in the same
directory), and the fact that the disk's path map is loaded with a `ListObjects` per directory where one
recursive listing would do.

## Context

Workload: https://github.com/ClickHouse/datasets — public datasets on one R2 bucket, attached read-only
by third parties anywhere in the world. The attach statements we publish currently carry
`use_adaptive_timeouts = false, request_timeout_ms = 10000`; with this setting they would instead carry
a first-byte budget appropriate for a reader on another continent and keep the fast retry.

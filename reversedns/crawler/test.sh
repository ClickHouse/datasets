#!/usr/bin/env bash
# End-to-end check of doh_crawler against the live resolver: builds, runs the unit tests, asks a
# handful of questions with known answers, and loads the output into the draft schema with
# clickhouse-local. Takes about ten seconds and a few hundred queries.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
CARGO="${CARGO:-$(command -v cargo || echo "$HOME/.cargo/bin/cargo")}"
"$CARGO" build --release --quiet
"$CARGO" test --release --quiet 2>&1 | grep -E '^test result'
bin=target/release/doh_crawler
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# Reverse: 1.0.0.0/24 is Cloudflare's, and 1.0.0.1 is the resolver itself.
"$bin" ptr --cidr 1.0.0.0/24 --stats-interval 0 -o "$tmp/ptr.json" 2>/dev/null
[ "$(wc -l < "$tmp/ptr.json")" = 256 ] || fail "1.0.0.0/24 did not give 256 rows"
grep -q '"data":"one.one.one.one".*"ip":"1.0.0.1"' "$tmp/ptr.json" || fail "1.0.0.1 is not one.one.one.one"

# Shards of one scan are disjoint and cover the set: 3 shards of a /20 give its 4096 addresses once.
for k in 0 1 2; do "$bin" ptr --cidr 8.8.0.0/20 --shard $k/3 --count-only; done | paste -sd+ | bc | grep -qx 4096 \
    || fail "shards of 8.8.0.0/20 do not add up to 4096"

# Forward: an existing name, a null MX, and a name that does not exist.
printf 'example.com\n# a comment\n\nthis-name-does-not-exist-7f3a9c.com\n' \
    | "$bin" forward --types A,MX --stats-interval 0 -o "$tmp/fwd.json" 2>/dev/null
[ "$(wc -l < "$tmp/fwd.json")" = 4 ] || fail "forward did not give 4 rows"
grep -q '"data":"0 \.".*"type":"MX"' "$tmp/fwd.json" || fail "example.com's null MX is not '0 .'"
grep -q '"name":"this-name-does-not-exist-7f3a9c.com","ra":true,"rd":true,"resolver":"[a-z]*","rtt_ms":[0-9.]*,"status":3' "$tmp/fwd.json" \
    || fail "a nonexistent name is not NXDOMAIN"

# The output loads into the draft schema as is.
clickhouse local --query "
    $(cat schema.sql)
    INSERT INTO dns_ptr SELECT today() AS scan, * FROM file('$tmp/ptr.json', JSONEachRow,
        'time DateTime64(3, ''UTC''), ip IPv4, resolver String, status UInt16, tc Bool, rd Bool, ra Bool, ad Bool, cd Bool,
         answers Array(Tuple(name String, type String, ttl UInt32, data String)), ede Array(Tuple(code UInt16, text String)),
         rtt_ms Float32, attempts UInt8, error String');
    INSERT INTO dns_forward SELECT today() AS scan, * FROM file('$tmp/fwd.json', JSONEachRow,
        'time DateTime64(3, ''UTC''), name String, type String, resolver String, status UInt16, tc Bool, rd Bool, ra Bool, ad Bool, cd Bool,
         answers Array(Tuple(name String, type String, ttl UInt32, data String)), ede Array(Tuple(code UInt16, text String)),
         rtt_ms Float32, attempts UInt8, error String');
    SELECT throwIf(count() != 256) FROM dns_ptr FORMAT Null;
    SELECT throwIf(domain != 'one.one.one.one') FROM dns_ptr WHERE ip = '1.0.0.1' FORMAT Null;
    SELECT throwIf(count() != 4) FROM dns_forward FORMAT Null;
" || fail "the output does not load into schema.sql"
echo "all checks passed"

#!/usr/bin/env bash
# Helpers for importing the reverse DNS scan from the ClickHouse Cloud service that holds it.

# The source table. Its columns came out of JSONExtract into a tuple named `t`, so the response
# header fields are literally called `t.Status`, `t.TC` and so on - a spelling that collides with
# subcolumn syntax and needs backticks everywhere. They are flattened on the way in.
RDNS_SRC_DB="${REVERSEDNS_CH_DB:-default}"
RDNS_SRC_TABLE="${REVERSEDNS_CH_TABLE:-dns_parsed}"

# rdns_remote [client options] - clickhouse client pointed at the source service.
#
# The password travels in the environment, never as an argument and never inside SQL. As an
# argument it would be visible in `ps` to every user on the box; inside SQL - which is what
# remoteSecure('host', 'db.table', 'user', 'password') would mean - it would be recorded verbatim
# in system.query_log on the writer, and that log is kept. Streaming Native over a pipe keeps the
# writer's own query to a bare INSERT.
rdns_remote() {
    CLICKHOUSE_PASSWORD="$REVERSEDNS_CH_PASSWORD" clickhouse client \
        --host "$REVERSEDNS_CH_HOST" --secure --user "$REVERSEDNS_CH_USER" \
        --receive_timeout 3600 --send_timeout 3600 "$@"
}

# The projection from the source schema onto ours. Column order has to match the target table.
rdns_select() {
    printf "SELECT time, ip, \`t.Status\` AS status, domain, \`t.TC\` AS tc, \`t.RD\` AS rd, \`t.RA\` AS ra, \`t.AD\` AS ad, \`t.CD\` AS cd FROM \`%s\`.\`%s\`" \
        "$RDNS_SRC_DB" "$RDNS_SRC_TABLE"
}

rdns_source_rows() { rdns_remote --query "SELECT count() FROM \`$RDNS_SRC_DB\`.\`$RDNS_SRC_TABLE\`"; }

# rdns_load_octet <staging table> <first octet>
# Copies one /8 of the address space. The source is sorted by ip, so the range is a primary key
# lookup on both ends and nothing scans the whole table.
#
# The stream lands in a scratch table first, and only a complete chunk is appended to the staging
# table. That is what makes the retry safe: a TLS connection dropped halfway leaves a partial
# chunk, and retrying straight into staging would duplicate whatever had already arrived. The
# scratch table is deliberately not on the dataset's disk - it takes the server's default, which is
# local - so a retry costs a local write rather than a round trip to the bucket.
rdns_load_octet() {
    local s="$1" o="$2" lo hi want got tries=0 tmp="${DATASET}_chunk_staging"
    lo=$(( o * 16777216 )); hi=$(( lo + 16777215 ))

    # How many rows this /8 should bring. Both ends are primary key bounds, so this reads the index
    # and not the data. It is worth a round trip per chunk for two reasons: a range with no rows at
    # all has to be recognised rather than streamed (a zero-row Native stream is not an empty
    # insert, it is NO_DATA_TO_INSERT - which is what 0.0.0.0/8, reserved and never scanned, does),
    # and knowing the count up front turns the copy into something that verifies itself.
    want="$(rdns_remote --query "SELECT count() FROM \`$RDNS_SRC_DB\`.\`$RDNS_SRC_TABLE\` WHERE toUInt32(ip) BETWEEN $lo AND $hi")"
    [ -n "$want" ] || die "$o.0.0.0/8: could not count the source"
    [ "$want" != 0 ] || return 0

    # Three attempts: the failure this guards against is a dropped connection partway through,
    # which is transient. A chunk that fails all three is fatal - a loader that shrugs off a
    # refusing source turns into a silently partial dataset.
    while :; do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$tmp\` $DROP_LIMITS" >/dev/null
        ch_query "CREATE TABLE \`$DB\`.\`$tmp\`
                  (time DateTime, ip IPv4, status UInt8, domain String,
                   tc Bool, rd Bool, ra Bool, ad Bool, cd Bool)
                  ENGINE = MergeTree ORDER BY ip" >/dev/null
        if rdns_remote --query "$(rdns_select) WHERE toUInt32(ip) BETWEEN $lo AND $hi FORMAT Native" \
           | ch --query "INSERT INTO \`$DB\`.\`$tmp\` FORMAT Native"; then
            got="$(table_rows "$tmp")"
            if [ "$got" = "$want" ]; then
                ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.\`$tmp\`"
                ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$tmp\` $DROP_LIMITS" >/dev/null
                return 0
            fi
            warn "$o.0.0.0/8: got $got rows, expected $want"
        fi
        tries=$(( tries + 1 ))
        [ "$tries" -lt 3 ] || die "$o.0.0.0/8 failed three times"
        warn "$o.0.0.0/8 failed, retrying ($tries/3)"
        sleep $(( tries * 10 ))
    done
}

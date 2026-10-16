# Three independent IP-to-AS mappings, kept side by side.
#
#   iptoasn.com      ip2asn-combined.tsv.gz   contiguous ranges with AS name and country; public domain
#   bgp.tools        table.jsonl              every prefix with its origin and a propagation count
#   DB-IP            dbip-asn-lite-<YYYY-MM>.csv.gz   a second, independently built range mapping; CC BY 4.0
#
# None of the three publishes a history: iptoasn and bgp.tools serve only the present, and DB-IP
# keeps the current and previous month. These tables therefore accumulate from the day they were
# first loaded, and a backfill is not possible - which is the whole reason to start accumulating.
#
# bgp.tools rejects the default User-Agent with 403. They ask for something that identifies the
# client, so the loader sends this repository's URL.

IP2ASN_IPTOASN_URL="${IP2ASN_IPTOASN_URL:-https://iptoasn.com/data/ip2asn-combined.tsv.gz}"
IP2ASN_BGPTOOLS_URL="${IP2ASN_BGPTOOLS_URL:-https://bgp.tools/table.jsonl}"
IP2ASN_DBIP_BASE="${IP2ASN_DBIP_BASE:-https://download.db-ip.com/free}"
IP2ASN_UA="${IP2ASN_UA:-ClickHouse public datasets (https://github.com/ClickHouse/datasets)}"
IP2ASN_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 900 -L)

ip2asn_ledger_has() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.ip2asn_files FINAL WHERE source = '$1' AND stem = '$2'" 2>/dev/null || echo 0)" != 0 ]
}
ip2asn_ledger_write() {
    ch_query "INSERT INTO \`$DB\`.ip2asn_files (source, stem, rows_loaded) VALUES ('$1', '$2', $3)" >/dev/null
}

# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches by *name*, and an unaliased expression matches nothing while exiting zero.

ip2asn_load_iptoasn() {
    local day; day="$(today_utc)"
    ip2asn_ledger_has iptoasn "$day" && { log "iptoasn: $day already loaded"; return 0; }
    local f="$WORK_DIR/ip2asn-combined.tsv.gz"
    "${IP2ASN_CURL[@]}" "$IP2ASN_IPTOASN_URL" -o "$f" || { warn "iptoasn: not fetched"; return 1; }

    local qid="ip2asn-iptoasn-$day"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local ip2asn_ranges "
        SELECT toIPv6(if(position(c1, ':') > 0, c1, '::ffff:' || c1)) AS range_start,
               toIPv6(if(position(c2, ':') > 0, c2, '::ffff:' || c2)) AS range_end,
               toDate('$day') AS snapshot_date,
               toUInt32OrZero(c3) AS asn,
               c4 AS country,
               c5 AS description
        FROM file('$f', TSV, 'c1 String, c2 String, c3 String, c4 String, c5 String')
        WHERE c1 != ''"; then
        warn "iptoasn: insert failed"; drop_parts_of ip2asn_ranges "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    ip2asn_ledger_write iptoasn "$day" "$rows"
    rm -f "$f"
    log "iptoasn $day: $(printf "%'d" "$rows") ranges"
}

ip2asn_load_bgptools() {
    local day; day="$(today_utc)"
    ip2asn_ledger_has bgptools "$day" && { log "bgptools: $day already loaded"; return 0; }
    local f="$WORK_DIR/bgptools-table.jsonl"
    "${IP2ASN_CURL[@]}" -A "$IP2ASN_UA" "$IP2ASN_BGPTOOLS_URL" -o "$f" || { warn "bgptools: not fetched"; return 1; }

    local qid="ip2asn-bgptools-$day"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local ip2asn_prefixes "
        WITH splitByChar('/', JSONExtractString(line, 'CIDR')) AS p
        SELECT toIPv6(if(position(p[1], ':') > 0, p[1], '::ffff:' || p[1])) AS prefix_ip,
               toUInt8OrZero(p[2]) AS prefix_length,
               toDate('$day') AS snapshot_date,
               toUInt32(JSONExtractUInt(line, 'ASN')) AS asn,
               toUInt32(JSONExtractUInt(line, 'Hits')) AS hits
        FROM file('$f', LineAsString)
        WHERE position(line, 'CIDR') > 0"; then
        warn "bgptools: insert failed"; drop_parts_of ip2asn_prefixes "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    ip2asn_ledger_write bgptools "$day" "$rows"
    rm -f "$f"
    log "bgptools $day: $(printf "%'d" "$rows") prefixes"
}

ip2asn_load_dbip() {
    local month="${1:-$(date -u +%Y-%m)}"
    ip2asn_ledger_has dbip "$month" && { log "dbip: $month already loaded"; return 0; }
    local f="$WORK_DIR/dbip-asn-lite.csv.gz"
    if ! "${IP2ASN_CURL[@]}" "$IP2ASN_DBIP_BASE/dbip-asn-lite-$month.csv.gz" -o "$f"; then
        log "dbip: $month is not published yet"
        return 0
    fi

    local qid="ip2asn-dbip-$month"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local ip2asn_dbip "
        SELECT toIPv6(if(position(c1, ':') > 0, c1, '::ffff:' || c1)) AS range_start,
               toIPv6(if(position(c2, ':') > 0, c2, '::ffff:' || c2)) AS range_end,
               toDate('$month-01') AS snapshot_month,
               toUInt32OrZero(c3) AS asn,
               c4 AS name
        FROM file('$f', CSV, 'c1 String, c2 String, c3 String, c4 String')
        WHERE c1 != ''"; then
        warn "dbip: insert failed"; drop_parts_of ip2asn_dbip "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    ip2asn_ledger_write dbip "$month" "$rows"
    rm -f "$f"
    log "dbip $month: $(printf "%'d" "$rows") ranges"
}

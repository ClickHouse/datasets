# Scans /16 blocks sequentially; a /16 is 256 parallel curl invocations of 256 multiplexed HTTP/2 requests each.
DOH="https://cloudflare-dns.com/dns-query"
PARALLEL_BLOCKS=200

# public_a <a>: 1 if the first octet is routable public space (skips 0, 10, 127, 224+)
public_a() { local a="$1"; [ "$a" -ge 1 ] && [ "$a" -ne 10 ] && [ "$a" -ne 127 ] && [ "$a" -lt 224 ] && echo 1 || echo 0; }

# scan_block16 <a> <b> <scan time>: resolves all 65536 PTR names of a.b.0.0/16 and inserts them.
scan_block16() {
    local a="$1" b="$2" t="$3"
    rm -rf blk && mkdir blk
    seq 0 255 | parallel --jobs "$PARALLEL_BLOCKS" --timeout 120 "
        curl -sS --http2 -w '\n' -H 'accept: application/dns-json' \$(for d in \$(seq 0 255); do printf -- '--next -s --http2 -H \"accept: application/dns-json\" \"$DOH?name=%d.{}.$b.$a.in-addr.arpa&type=PTR\" ' \$d; done | sed 's/^--next -s --http2 -H \"accept: application\/dns-json\" //') > blk/{}.json 2>/dev/null || true"
    ch_insert_local rdns "
        WITH JSONExtract(line, 'Tuple(Status UInt8, Question Array(Tuple(name String)), Answer Array(Tuple(name String, type UInt8, TTL UInt32, data String)))') AS r,
             tupleElement(r.Question[1], 'name') AS q
        SELECT toDateTime('$t') AS time,
               toIPv4(byteSwap(IPv4StringToNum(extract(q, '^(\\d+\\.\\d+\\.\\d+\\.\\d+)\\.')))) AS ip,
               r.Status AS status,
               replaceRegexpOne(tupleElement(r.Answer[1], 'data'), '\\.\$', '') AS domain,
               tupleElement(r.Answer[1], 'TTL') AS ttl
        FROM file('blk/*.json', LineAsString) WHERE startsWith(line, '{') AND q != ''"
    rm -rf blk
}

# scan_all <scan time>: resumes from the last scanned /16 of this scan.
scan_all() {
    local t="$1" start a b
    start="$(ch_query "SELECT if(count() = 0, 16777216, intDiv(toUInt32(max(ip)), 65536) + 1) FROM \`$DB\`.rdns WHERE time = toDateTime('$t')")"
    [ "$start" != 16777216 ] || start=65536   # 1.0.0.0
    for n in $(seq "$start" 57343); do   # up to 223.255.0.0/16
        a=$(( n / 256 )); b=$(( n % 256 ))
        [ "$(public_a $a)" = 1 ] || continue
        if [ "$a" = 169 ] && [ "$b" = 254 ]; then continue; fi
        if [ "$a" = 172 ] && [ "$b" -ge 16 ] && [ "$b" -le 31 ]; then continue; fi
        if [ "$a" = 192 ] && [ "$b" = 168 ]; then continue; fi
        scan_block16 "$a" "$b" "$t"
        [ "$b" != 0 ] || log "scanned through $a.0.0.0/8 ($(table_rows rdns) rows)"
    done
}

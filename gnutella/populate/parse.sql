-- Parses the lines of one Leipzig Gnutella trace file (read as LineAsString from stdin, the table
-- `table`) into gnutella_events columns, plus `ok`: whether the line has the exact shape of its
-- event type. populate/run.sh puts the lines that are not ok into gnutella_malformed_lines.
--
-- The shapes are those of the trace's readme.txt, one fixed key order per event type:
--   PING     GUID HOPS TTL PAYLOAD CON IP
--   PONG     GUID HOPS TTL PAYLOAD CON IP FILES BYTES PORT
--   QUERY    GUID HOPS TTL PAYLOAD CON IP SPEED STRING [EXTENSION]
--   HIT      GUID HOPS TTL PAYLOAD CON IP PORT SPEED RESULTS (SIZE SHA1 NAME)*
--   CONNECT  IP PORT UP MODE CLIENT
--   CLOSE    IP
-- Two things rule out a regular expression over the whole line. The logger wrote quoted values
-- without escaping them (a query for a lone backslash is STRING:"\"), and they hold raw bytes in
-- whatever encoding the sender used, which ClickHouse's UTF-8 regular expressions cannot match
-- with `.`. So patterns only ever match the ASCII keys and numbers, and a quoted value is cut out by
-- byte position: from its opening quote to the last place the next key starts (or the end of the
-- line), and it must end with a closing quote. A value that contains the next key itself, or a line
-- that breaks off and runs into the next event, does not fit, and the line is malformed.
--
-- Run it with short_circuit_function_evaluation = 'disable': with short-circuiting, the lambdas
-- under if/multiIf cost about 10 KB a row in memory (95 GiB on one 2-million-line day). So every
-- branch is computed for every line, and a conversion is given its field only on a line that
-- parsed and a harmless '0' otherwise; on a parsed line it throws on anything out of range.
--
-- {trace} is replaced by the file's date, YYYY-MM-DD.
SELECT
    toDate('{trace}') AS trace,
    toDateTime(toUInt32(if(ok, ts, '0')), 'UTC') AS time,
    type,
    ok,
    if(ok AND is_msg, h[1], NULL) AS guid,
    if(ok AND is_msg, accurateCast(if(ok AND is_msg, h[2], '0'), 'UInt8'), NULL) AS hops,
    if(ok AND is_msg, accurateCast(if(ok AND is_msg, h[3], '0'), 'UInt8'), NULL) AS ttl,
    if(ok AND is_msg, accurateCast(if(ok AND is_msg, h[4], '0'), 'UInt32'), NULL) AS payload,
    if(ok AND is_msg, toIPv4(if(ok AND is_msg, h[5], '0.0.0.0')), NULL) AS con,
    toIPv4(if(ok, ip_s, '0.0.0.0')) AS ip,
    multiIf(NOT ok, NULL, type = 'PONG', accurateCast(if(ok AND type = 'PONG', pg[3], '0'), 'UInt16'), type = 'HIT', accurateCast(if(ok AND type = 'HIT', ht[1], '0'), 'UInt16'),
            type = 'CONNECT', accurateCast(if(ok AND type = 'CONNECT', c[2], '0'), 'UInt16'), NULL) AS port,
    multiIf(NOT ok, NULL, type = 'QUERY', accurateCast(if(ok AND type = 'QUERY', qs[1], '0'), 'UInt32'), type = 'HIT', accurateCast(if(ok AND type = 'HIT', ht[2], '0'), 'UInt32'), NULL) AS speed,
    if(ok AND type = 'PONG', accurateCast(if(ok AND type = 'PONG', pg[1], '0'), 'UInt32'), NULL) AS files,
    if(ok AND type = 'PONG', accurateCast(if(ok AND type = 'PONG', pg[2], '0'), 'UInt64'), NULL) AS bytes,
    if(ok AND type = 'QUERY', q_string, NULL) AS query,
    if(ok AND type = 'QUERY' AND ext_at > 0, q_ext, NULL) AS extension,
    if(ok AND type = 'HIT', accurateCast(if(ok AND type = 'HIT', ht[3], '0'), 'UInt16'), NULL) AS results,
    arrayMap(p -> (accurateCast(p.1[1], 'UInt64'), p.1[2], p.2), if(ok AND type = 'HIT', hit_parts, []))
        :: Array(Tuple(size UInt64, sha1 String, name String)) AS hits,
    if(ok AND type = 'CONNECT', toDateTime(accurateCast(if(ok AND type = 'CONNECT', c[3], '0'), 'UInt32'), 'UTC'), NULL) AS up,
    if(ok AND type = 'CONNECT', c[4], NULL) AS mode,
    if(ok AND type = 'CONNECT', c_client, NULL) AS client,
    line
FROM
(
    SELECT
        line,
        -- the timestamp and the event type
        extractGroups(line, '^(\\d+) ([A-Z]+) ') AS tt,
        tt[1] AS ts,
        tt[2] AS type,
        substring(line, length(ts) + length(type) + 3) AS rest,
        type IN ('PING', 'PONG', 'QUERY', 'HIT') AS is_msg,

        -- the six fields every message starts with (34 bytes of keys), and what follows them
        if(is_msg, extractGroups(rest, '^GUID:([0-9a-f]+) HOPS:(\\d+) TTL:(\\d+) PAYLOAD:(\\d+) CON:([0-9.]+) IP:([0-9.]+)'), []) AS h,
        substring(rest, length(h[1]) + length(h[2]) + length(h[3]) + length(h[4]) + length(h[5]) + length(h[6]) + 35) AS after,

        if(type = 'PONG', extractGroups(after, '^ FILES:(\\d+) BYTES:(\\d+) PORT:(\\d+)$'), []) AS pg,

        -- QUERY: SPEED, then STRING:"..." up to the last `" EXTENSION:"` (13 bytes) or the end
        if(type = 'QUERY', extractGroups(after, '^ SPEED:(\\d+) STRING:"'), []) AS qs,
        substring(after, length(qs[1]) + 17) AS q_tail,
        position(reverse(q_tail), reverse('" EXTENSION:"')) AS ext_at,
        if(ext_at > 0, substring(q_tail, 1, length(q_tail) - ext_at - 12), substring(q_tail, 1, length(q_tail) - 1)) AS q_string,
        if(ext_at > 1, substring(q_tail, length(q_tail) - ext_at + 2, ext_at - 2), '') AS q_ext,
        endsWith(q_tail, '"') AND ext_at != 1 AS q_closed,

        -- HIT: PORT SPEED RESULTS (22 bytes of keys), then ` SIZE:n SHA1:x NAME:"..."` per result
        if(type = 'HIT', extractGroups(after, '^ PORT:(\\d+) SPEED:(\\d+) RESULTS:(\\d+)'), []) AS ht,
        substring(after, length(ht[1]) + length(ht[2]) + length(ht[3]) + 23) AS hit_rest,
        arrayPopFront(splitByString(' SIZE:', hit_rest)) AS hit_raw,
        arrayMap(p -> (extractGroups(p, '^(\\d+) SHA1:([A-Z2-7]*|-) NAME:"') AS pm,
                       substring(p, length(pm[1]) + length(pm[2]) + 14, length(p) - length(pm[1]) - length(pm[2]) - 14)),
                 hit_raw) AS hit_parts,
        hit_rest = '' OR (startsWith(hit_rest, ' SIZE:')
            AND arrayAll((p, raw) -> length(p.1) = 2 AND endsWith(raw, '"'), hit_parts, hit_raw)) AS hits_ok,

        -- CONNECT: IP PORT UP MODE (28 bytes of keys), then CLIENT:"..." to the end of the line
        if(type = 'CONNECT', extractGroups(rest, '^IP:([0-9.]+) PORT:(\\d+) UP:(\\d+) MODE:([A-Z]*) CLIENT:"'), []) AS c,
        substring(rest, length(c[1]) + length(c[2]) + length(c[3]) + length(c[4]) + 29) AS c_tail,
        substring(c_tail, 1, length(c_tail) - 1) AS c_client,

        if(type = 'CLOSE', extractGroups(rest, '^IP:([0-9.]+)$'), []) AS cl,
        multiIf(is_msg, h[6], type = 'CONNECT', c[1], cl[1]) AS ip_s,

        length(tt) = 2 AND multiIf(
            type = 'PING', length(h) = 6 AND after = '',
            type = 'PONG', length(h) = 6 AND length(pg) = 3,
            type = 'QUERY', length(h) = 6 AND length(qs) = 1 AND q_closed,
            type = 'HIT', length(h) = 6 AND length(ht) = 3 AND hits_ok,
            type = 'CONNECT', length(c) = 4 AND endsWith(c_tail, '"'),
            type = 'CLOSE', length(cl) = 1,
            0) AND isIPv4String(ip_s)
               AND (NOT is_msg OR isIPv4String(h[5])) AS ok
    FROM table
)

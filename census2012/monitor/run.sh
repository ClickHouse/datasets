#!/usr/bin/env bash
# runner: inline
# The census is a backfill of weeks, so every check here has to hold while it is half loaded: they
# compare the tables against the loader's own record of what it put in them, rather than against the
# 265 billion records the finished thing will have.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows census2012_files 100

# The loader writes a row to census2012_files only once a file's records are in, so the two must
# agree exactly. They stop agreeing if an insert half-succeeded, or if a retry loaded a file twice.
for pair in \
    "icmp_ping:census2012_icmp_ping" \
    "rdns:census2012_rdns" \
    "hostprobes:census2012_hostprobes" \
    "syncscan:census2012_syncscan" \
    "tcpip_fp:census2012_tcpip_fingerprints" \
    "serviceprobes:census2012_serviceprobes" \
    "traceroute:census2012_traceroute" \
    "IP_ID_Sequence:census2012_ip_id_sequence"; do
    comp="${pair%%:*}"; table="${pair#*:}"
    assert_query "$table holds exactly what the loader recorded" "
        SELECT (SELECT count() FROM \`$DB\`.\`$table\`)
             = (SELECT sum(rows) FROM \`$DB\`.census2012_files FINAL WHERE component = '$comp')"
done

assert_query "no more files than the census has" "
    SELECT count() <= 244428 FROM \`$DB\`.census2012_files FINAL"

# An address that failed to parse becomes 0.0.0.0, which is not an address the census probed.
assert_query "addresses parsed" "
    SELECT count() = 0 OR countIf(ip = toIPv4('0.0.0.0')) = 0
    FROM \`$DB\`.census2012_tcpip_fingerprints"

# The scan ran from March to December 2012. A handful of devices had broken clocks; a lot of them
# would mean the timestamp column is being read wrong.
assert_query "timestamps are from 2012" "
    SELECT count() = 0 OR countIf(time < '2012-01-01' OR time >= '2013-01-01') / count() < 0.01
    FROM \`$DB\`.census2012_tcpip_fingerprints"

# Four documented shapes of ping result; 'other' is the parser admitting it met a fifth.
assert_query "ping results are in their documented shapes" "
    SELECT count() = 0 OR countIf(kind = 'other') / count() < 0.001
    FROM \`$DB\`.census2012_icmp_ping"

# A lookup returned a name or an error, almost always - never both, and neither for 340,390
# rows of 10,575,805,741. Those are the census's own empty answers, three in a hundred
# thousand, and they are in the published data rather than lost on the way in. Bounded, so
# that a parse that started dropping names would still show: it would not stop at 0.003%.
assert_query "a reverse lookup has a name or an error" "
    SELECT count() = 0
        OR (countIf(name != '' AND error != 0) = 0
            AND countIf(name = '' AND error = 0) / count() < 0.0001)
    FROM \`$DB\`.census2012_rdns"

# A syncscan row is a verdict about a set of ports, so the set cannot be empty.
assert_query "every syncscan row names its ports" "
    SELECT count() = 0 OR countIf(empty(ports)) = 0
    FROM \`$DB\`.census2012_syncscan"

# The banners are stored quoted-printable and decoded by an ALIAS column; this is that column doing
# its job rather than returning the escaped text.
assert_query "banners decode" "
    SELECT count() = 0 OR countIf(position(response, '=20') > 0) / count() < 0.01
    FROM (SELECT response FROM \`$DB\`.census2012_serviceprobes WHERE response_qp != '' LIMIT 100000)"

monitor_finish

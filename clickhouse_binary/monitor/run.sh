#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

V="\`$DB\`.clickhouse_binary_versions"
B="\`$DB\`.clickhouse_binary_bytes"
S="\`$DB\`.clickhouse_binary_symbols"
KEY="version_major, version_minor, version_patch, version_addendum, arch"

# 2,526 binaries were listed on 2026-12-03; a few a week are added.
assert_min_rows clickhouse_binary_versions 2400
assert_unique clickhouse_binary_versions "$KEY"
assert_unique clickhouse_binary_versions "version, arch"
# ClickHouse releases every week, and the update runs daily.
assert_query "the newest binary was built in the last 10 days (releases come every few days; a stale table is a broken update)" "
    SELECT max(mtime) >= now() - INTERVAL 10 DAY FROM $V"

# The versions row is written last, after its bytes and symbols were counted, so the three tables
# must agree. The bytes are reconciled through system.parts - per partition, and a partition is a
# binary - because counting 1.4 trillion rows by key is not a health check.
assert_query "every binary's byte count is its file size, and no partition lacks a versions row" "
    SELECT count() = 0 FROM (
        SELECT p.partition AS partition, p.rows AS rows, v.file_size AS file_size
        FROM (SELECT partition, sum(rows) AS rows FROM system.parts
              WHERE database = '$DB' AND table = 'clickhouse_binary_bytes' AND active
              GROUP BY partition) AS p
        FULL OUTER JOIN (
              SELECT toString(($KEY)) AS partition, file_size FROM $V) AS v
        USING (partition)
        WHERE p.rows != v.file_size OR p.partition = '' OR v.file_size = 0)"
assert_query "every binary's symbol count matches its versions row" "
    SELECT count() = 0 FROM (
        SELECT $KEY, count() AS n FROM $S GROUP BY $KEY
        SETTINGS optimize_aggregation_in_order = 1) AS s
    FULL OUTER JOIN (SELECT $KEY, symbols FROM $V) AS v USING ($KEY)
    WHERE s.n != v.symbols"

# THE INDEPENDENT WITNESS. sha256 was taken from the file before anything was inserted; the bytes,
# put back together in offset order, must hash to it. Two binaries picked at random per run (under
# 400 MB, so the reassembled string stays well inside the 8 GB a check may use).
while IFS=$'\t' read -r ma mi pa ad ar; do
    assert_query "binary $ma.$mi.$pa.$ad/$ar reassembled from its bytes has the file's SHA256" "
        SELECT (SELECT SHA256(groupConcat(char(byte))) FROM (
                    SELECT byte FROM $B
                    WHERE (version_major, version_minor, version_patch, version_addendum, arch)
                          = ($ma, $mi, $pa, $ad, '$ar')
                    ORDER BY offset))
             = (SELECT sha256 FROM $V
                WHERE (version_major, version_minor, version_patch, version_addendum, arch)
                      = ($ma, $mi, $pa, $ad, '$ar'))
        SETTINGS max_threads = 1"
done < <(ch_query "SELECT $KEY FROM $V WHERE file_size < 400000000 ORDER BY rand() LIMIT 2")

# Where the symbols come from, by era: a binary with no symbols at all would be a stripped package
# this loader does not know how to read.
assert_query "every binary has symbols" "SELECT countIf(symbol_source = 'none' OR symbols = 0) = 0 FROM $V"
# The section table came out empty for every row once, silently, through a Nested-column trap in
# the loader (see lib.sh); a .text section is in every one of these binaries.
assert_query "every binary has its section and segment tables" "
    SELECT countIf(NOT has(sections.name, '.text') OR empty(segments.type)) = 0 FROM $V"

log "binaries by architecture: $(ch_query "
    SELECT arrayStringConcat(groupArray(concat(toString(arch), ' ', toString(n))), ', ')
    FROM (SELECT arch, count() AS n FROM $V GROUP BY arch ORDER BY arch)")"
log "bytes: $(ch_query "SELECT formatReadableQuantity(sum(file_size)) FROM $V"), symbol sources: $(ch_query "
    SELECT arrayStringConcat(groupArray(concat(symbol_source, ' ', toString(n))), ', ')
    FROM (SELECT symbol_source, count() AS n FROM $V GROUP BY symbol_source ORDER BY n DESC)")"
monitor_finish

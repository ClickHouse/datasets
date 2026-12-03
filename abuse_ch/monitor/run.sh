#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 2026-12-03: 7,980 C2 servers, 11,413 certificates, 97 JA3 fingerprints, 2,080 YARA rules. The
# lists only grow (Feodo and JA3 are frozen); YARAhub rules can be withdrawn, so a margin there.
assert_min_rows abuse_ch_feodo_c2 7900
assert_min_rows abuse_ch_ssl_certificates 11000
assert_min_rows abuse_ch_ja3_fingerprints 97
assert_min_rows abuse_ch_yara_rules 1800

NEWEST="(SELECT max(loaded_at) FROM \`$DB\`.abuse_ch_files)"
# Each table is replaced whole from one export, so the newest build's numbers must be the tables'
# counts, and each CSV's rows must be what its own footer announced.
for pair in feodo:abuse_ch_feodo_c2 sslbl:abuse_ch_ssl_certificates ja3:abuse_ch_ja3_fingerprints yaraify:abuse_ch_yara_rules; do
    export="${pair%%:*}"; table="${pair#*:}"
    assert_query "$table holds exactly the rows of the newest $export export" "
        SELECT (SELECT records = rows AND (announced IS NULL OR announced = records)
                FROM \`$DB\`.abuse_ch_files FINAL WHERE export = '$export' AND loaded_at = $NEWEST)
           AND (SELECT rows FROM \`$DB\`.abuse_ch_files FINAL WHERE export = '$export' AND loaded_at = $NEWEST)
             = (SELECT count() FROM \`$DB\`.\`$table\`)"
done
assert_query "the newest build read all four exports" "
    SELECT count() = 4 FROM \`$DB\`.abuse_ch_files FINAL WHERE loaded_at = $NEWEST"

# Daily cron; three days covers an abuse.ch outage over a weekend.
assert_query "the newest build is recent" "
    SELECT max(loaded_at) >= now() - INTERVAL 3 DAY FROM \`$DB\`.abuse_ch_files"
# SSLBL is the live list: a certificate most days (2,707 in 2026 to 2026-12-02).
assert_query "SSLBL listed a certificate in the last 30 days" "
    SELECT max(listed_at) >= now() - INTERVAL 30 DAY FROM \`$DB\`.abuse_ch_ssl_certificates"
assert_query "SSLBL starts in 2014" "
    SELECT toYear(min(listed_at)) = 2014 FROM \`$DB\`.abuse_ch_ssl_certificates"

# Positional reading: a shifted column puts dates into names or names into statuses.
assert_query "C2 statuses are online or offline" "
    SELECT countIf(status NOT IN ('online', 'offline')) = 0 FROM \`$DB\`.abuse_ch_feodo_c2"
assert_query "C2 servers were last online no earlier than first seen" "
    SELECT countIf(last_online < toDate(first_seen)) = 0 FROM \`$DB\`.abuse_ch_feodo_c2"
assert_query "malware families look like names" "
    SELECT countIf(malware = '' OR match(malware, '^[0-9]')) = 0 FROM \`$DB\`.abuse_ch_feodo_c2"
assert_unique abuse_ch_ssl_certificates "sha1"
assert_unique abuse_ch_ja3_fingerprints "ja3_md5"

# The rules: every one has a licence (YARAhub requires one), and its text is a rule.
assert_query "every YARA rule has a licence" "
    SELECT countIf(license = '') = 0 FROM \`$DB\`.abuse_ch_yara_rules"
assert_query "every YARA rule's source is the rule" "
    SELECT countIf(NOT (match(source, concat('(^|\\\\s)rule\\\\s+', rule_name, '\\\\b')) AND endsWith(source, '}'))) = 0
    FROM \`$DB\`.abuse_ch_yara_rules"
assert_unique abuse_ch_yara_rules "file, rule_index"

monitor_finish

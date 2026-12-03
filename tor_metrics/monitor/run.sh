#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# The newest ledger row of each (archive, table): what the table should hold from that archive.
LATEST="SELECT type, archive, tbl, month, argMax(last_modified, loaded_at) AS last_modified,
               argMax(files, loaded_at) AS files, argMax(staged, loaded_at) AS staged,
               argMax(present, loaded_at) AS present
        FROM \`$DB\`.tor_archives GROUP BY type, archive, tbl, month"

# Every archive in CollecTor's listing has been loaded, at its current Last-Modified unless it
# changed in the last two days (the update runs daily, after CollecTor's own daily rewrite).
# Checked against the source, not against the ledger alone: a run that stopped early leaves a
# ledger that agrees with the tables and is still missing months.
for type in $TOR_TYPES_DEFAULT; do
    listing="$(tor_listing "$type" 2>&1)" || { monitor_fail "$type: could not read the CollecTor listing: $(tail -1 <<<"$listing")"; continue; }
    values="$(awk -F'\t' -v q="'" '{printf "%s(%s%s%s, %s%s:00%s)", (NR > 1 ? ", " : ""), q, $1, q, q, $2, q}' <<<"$listing")"
    assert_query "$type: every archive CollecTor lists ($(grep -c . <<<"$listing")) is loaded at its current version" "
        SELECT count() = 0 FROM (SELECT tupleElement(x, 1) AS archive, toDateTime(tupleElement(x, 2)) AS lm
                                 FROM (SELECT arrayJoin([$values]) AS x)) AS l
        LEFT JOIN (SELECT archive, max(last_modified) AS loaded_lm FROM \`$DB\`.tor_archives
                   WHERE type = '$type' GROUP BY archive) AS d USING (archive)
        WHERE d.loaded_lm < l.lm AND l.lm < now() - INTERVAL 2 DAY"
done

# The ledger agrees with the tables: the newest `present` of every archive sums to the count.
for t in tor_consensuses tor_consensus_entries tor_server_descriptors tor_exit_lists; do
    assert_query "$t: the ledger's rows per archive sum to the table" "
        SELECT (SELECT sum(present) FROM ($LATEST) WHERE tbl = '$t') = (SELECT count() FROM \`$DB\`.$t)"
done

# Against the archives themselves. Every consensus file is one row of tor_consensuses, so a month
# holds as many as tar found in its archive; and every relay a consensus lists (its "r" lines,
# counted from the text) is one row of tor_consensus_entries.
assert_query "tor_consensuses: each month holds as many consensuses as its archive has files" "
    SELECT count() = 0 FROM ($LATEST) AS l
    LEFT JOIN (SELECT toStartOfMonth(valid_after) AS month, count() AS n FROM \`$DB\`.tor_consensuses GROUP BY month) AS c USING (month)
    WHERE l.tbl = 'tor_consensuses' AND l.files != c.n"
assert_query "tor_consensus_entries: each month holds every relay its consensuses list" "
    SELECT count() = 0 FROM (SELECT toStartOfMonth(valid_after) AS month, sum(relays) AS want FROM \`$DB\`.tor_consensuses GROUP BY month) AS c
    FULL JOIN (SELECT toStartOfMonth(valid_after) AS month, count() AS got FROM \`$DB\`.tor_consensus_entries GROUP BY month) AS e USING (month)
    WHERE c.want != e.got"
assert_query "tor_exit_lists: each month holds as many hourly lists as its archive has files" "
    SELECT count() = 0 FROM ($LATEST) AS l
    LEFT JOIN (SELECT archive, uniqExact(list_time) AS n FROM \`$DB\`.tor_exit_lists GROUP BY archive) AS e USING (archive)
    WHERE l.tbl = 'tor_exit_lists' AND l.files != e.n"
# A descriptor in two neighbouring archives is kept once, so an archive may contribute fewer rows
# than it staged, never more, and never far fewer than it has files: 5.5% of 2026-10 overlapped
# its neighbours. Staged, not files, is the upper bound: a file can hold many descriptors (one in
# 2026-04 holds 320,861, so that archive stages 851,207 rows from 530,412 files). The lower bound
# is for finished months only: CollecTor files a descriptor by the month it collected it, and early
# in a month most of what it has collected was published the month before and is already loaded
# from that archive - on 2026-12-03 the 2026-12 archive held 55,585 descriptors, 34,575 of them
# published 2026-11-25..30 and present from 2026-11, so it contributed 38% of its files.
assert_query "tor_server_descriptors: every archive contributed its files, less overlap with its neighbours" "
    SELECT countIf(present > staged OR (present < files * 0.8 AND month < toStartOfMonth(today()))) = 0
    FROM ($LATEST) WHERE tbl = 'tor_server_descriptors'"

# No row twice. Each of these is the natural key the update's anti-join relies on.
assert_unique tor_consensus_entries "fingerprint, valid_after"
assert_unique tor_consensuses "valid_after"
assert_unique tor_server_descriptors "descriptor_digest"
assert_unique tor_exit_lists "fingerprint, list_time, exit_address"

# Coverage: whole history, measured on 2026-11-28. A load that stopped part way satisfies every
# ratio above and fails these.
assert_query "consensuses start in 2007-10" "SELECT toStartOfMonth(min(valid_after)) = '2007-10-01' FROM \`$DB\`.tor_consensuses"
assert_query "server descriptors start in 2005-12" "SELECT toStartOfMonth(min(published)) <= '2005-12-01' FROM \`$DB\`.tor_server_descriptors"
assert_query "exit lists start in 2010-02" "SELECT toStartOfMonth(min(list_time)) = '2010-02-01' FROM \`$DB\`.tor_exit_lists"
assert_min_rows tor_consensuses 160000
assert_min_rows tor_consensus_entries 900000000
assert_min_rows tor_server_descriptors 50000000
assert_min_rows tor_exit_lists 100000000

# Fresh: CollecTor appends daily and the update runs daily.
assert_fresh tor_consensuses valid_after '2 DAY'
assert_fresh tor_server_descriptors published '2 DAY'
assert_fresh tor_exit_lists list_time '2 DAY'
assert_query "the last 30 days have an hourly consensus for at least 95% of hours" "
    SELECT count() >= 0.95 * 720 FROM \`$DB\`.tor_consensuses
    WHERE valid_after >= toStartOfDay(now()) - INTERVAL 32 DAY AND valid_after < toStartOfDay(now()) - INTERVAL 2 DAY"

# The parse. Positional fields shifted by a format change would land in the wrong columns rather
# than fail, and these are what would show it.
assert_query "fingerprints and digests are 40 hex digits" "
    SELECT countIf(NOT match(fingerprint, '^[0-9A-F]{40}\$') OR NOT match(descriptor_digest, '^[0-9A-F]{40}\$')) = 0
    FROM \`$DB\`.tor_consensus_entries WHERE valid_after >= now() - INTERVAL 40 DAY"
# A consensus with no signatures is a truncated copy in CollecTor (two known: 2020-11-23 06:00,
# 2,300 relays, and 2026-01-29 10:00, 136); more than a handful means the footer parse is wrong.
assert_query "truncated consensuses (no signatures) are rare" "
    SELECT countIf(signatures = 0) <= 10 FROM \`$DB\`.tor_consensuses"
# Signed ones: a truncated copy lists what it kept (2026-01-29 10:00 has 136 relays).
assert_query "every signed consensus since 2009 lists at least 1,000 relays" "
    SELECT countIf(relays < 1000) = 0 FROM \`$DB\`.tor_consensuses WHERE valid_after >= '2009-01-01' AND signatures > 0"
# Not all: 35 of the 641 consensuses of 2026-11 (consensus method 38) have a directory footer
# with no bandwidth-weights line in the source itself.
assert_query "nearly every consensus since 2012 has bandwidth weights" "
    SELECT countIf(empty(bandwidth_weights)) < 0.1 * count() FROM \`$DB\`.tor_consensuses WHERE valid_after >= '2012-01-01'"
# Flags and a bandwidth on every entry. Not the version: a relay may omit the "v" line (63 of
# 8.7 M entries in late 2026, all one non-standard implementation).
assert_query "recent consensus entries all carry flags and a bandwidth, and nearly all a version" "
    SELECT countIf(empty(flags) OR bandwidth IS NULL) = 0 AND countIf(version = '') < 0.001 * count()
    FROM \`$DB\`.tor_consensus_entries WHERE valid_after >= now() - INTERVAL 40 DAY
      -- The last relay of a truncated consensus may have lost its later lines; see lib.sh.
      AND valid_after NOT IN (SELECT valid_after FROM \`$DB\`.tor_consensuses WHERE signatures = 0)"
assert_query "recent server descriptors have a platform and a bandwidth" "
    SELECT countIf(platform = '') < 0.01 * count() AND countIf(bandwidth_observed = 0 AND bandwidth_rate = 0) = 0
    FROM \`$DB\`.tor_server_descriptors WHERE published >= now() - INTERVAL 40 DAY"
# The consensus names the descriptor it was built from by digest. Measured 2026-10: 99.9% of
# entries find it in the server descriptors; 2008-03, 98.6% within the same month's archive.
# A digest computed over the wrong span of text would find none.
assert_query "the consensus's descriptor digests are found among the server descriptors" "
    SELECT countIf(descriptor_digest IN (
               SELECT descriptor_digest FROM \`$DB\`.tor_server_descriptors
               WHERE published >= toStartOfMonth(now()) - INTERVAL 3 MONTH)) >= 0.98 * count()
    FROM \`$DB\`.tor_consensus_entries
    WHERE valid_after >= toStartOfMonth(now()) - INTERVAL 1 MONTH AND valid_after < toStartOfMonth(now())"

monitor_finish

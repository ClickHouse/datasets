#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# Estimates from the files measured on 2026-11-28 (52 k rows on the first raw day, 133-140 k on
# recent ones; ~3 k filtered rows a day), with room below them.
assert_min_rows third_eye_chyrons 300000000
assert_min_rows third_eye_toots 8000000
assert_min_rows third_eye_files 6300

# Against the source's own list. Every daily file the item metadata names, once it has settled,
# must be in the ledger under the md5 the metadata gives it now. This is the check that a backfill
# which stopped early, an update that has not run, or a rewrite that was never picked up would all
# fail - row counts and date ranges are satisfied by a fraction of the archive, this is not.
third_eye_listing
third_eye_ledger > "$WORK_DIR/ledger.tsv"
missing="$(third_eye_settled | awk -F'\t' 'FILENAME == ARGV[1] { m[$1] = $2; next }
                                           !($2 in m) || m[$2] != $5 { print $2 }' "$WORK_DIR/ledger.tsv" - )"
assert_query "every settled file the item lists is loaded, at its current md5 ($(grep -c . <<<"$missing") missing or stale$( [ -z "$missing" ] || printf ': %s' "$(head -5 <<<"$missing" | paste -sd' ')"))" \
    "SELECT $(grep -c . <<<"$missing") = 0"
gone="$(awk -F'\t' 'FILENAME == ARGV[1] { s[$2] = 1; next } !($1 in s) { print $1 }' "$WORK_DIR/source.tsv" "$WORK_DIR/ledger.tsv")"
assert_query "nothing in the ledger has disappeared from the item ($(grep -c . <<<"$gone") gone$( [ -z "$gone" ] || printf ': %s' "$(head -5 <<<"$gone" | paste -sd' ')"))" \
    "SELECT $(grep -c . <<<"$gone") = 0"

# Two independent counters, per table and per day: awk's count of the file went into the ledger,
# the table's own count is taken here. A day that was loaded twice, half loaded, or loaded with no
# ledger row shows up as a day on which they differ.
for kind in chyrons toots; do
    t="$(third_eye_table "$kind")"
    assert_query "$t holds what the ledger says was loaded" "
        SELECT (SELECT count() FROM \`$DB\`.$t)
             = (SELECT sum(rows_loaded) FROM \`$DB\`.third_eye_files FINAL WHERE kind = '$kind')"
    assert_query "$t agrees with the ledger day by day" "
        SELECT count() = 0 FROM (
            SELECT d, sum(t) AS t, sum(l) AS l FROM (
                SELECT toDate(time) AS d, count() AS t, 0 AS l FROM \`$DB\`.$t GROUP BY d
                UNION ALL
                SELECT date AS d, 0 AS t, sum(rows_loaded) AS l FROM \`$DB\`.third_eye_files FINAL
                WHERE kind = '$kind' GROUP BY d)
            GROUP BY d HAVING t != l)"
done
# The parser's refusals - lines with fewer than five fields or a timestamp outside the file's
# day. None in the files sampled; a few would be the source, a lot would be the parser.
assert_query "the parser refused almost no lines" "
    SELECT sum(lines - rows_loaded) / sum(lines) < 0.0001 FROM \`$DB\`.third_eye_files FINAL"

# Where the archive starts: raw on 2017-08-25, filtered on 2017-09-07, both stated in the item.
assert_query "the raw feed starts on 2017-08-25" "
    SELECT min(date) = '2017-08-25' FROM \`$DB\`.third_eye_files FINAL WHERE kind = 'chyrons'"
assert_query "the filtered feed starts on 2017-09-07" "
    SELECT min(date) = '2017-09-07' FROM \`$DB\`.third_eye_files FINAL WHERE kind = 'toots'"

# Live source. The table runs about five days behind (a file is loaded after 72 hours of
# stillness, and the final version of a day is written two days after it); ten days is a missed
# week of updates, or the archive stopping - which, for the record, it did for five months in 2021.
assert_fresh third_eye_chyrons time '10 DAY'
assert_fresh third_eye_toots time '10 DAY'

# The shape of the data. Channel codes are the TV News Archive's; MSNBCW became MSNOW in November
# 2025. Anything else would mean the columns had shifted.
assert_query "channels are the four the project captures" "
    SELECT countIf(channel NOT IN ('BBCNEWS', 'CNNW', 'FOXNEWSW', 'MSNBCW', 'MSNOW')) = 0
    FROM \`$DB\`.third_eye_chyrons"
assert_query "every non-empty show identifier begins with its row's channel" "
    SELECT countIf(show != '' AND NOT startsWith(show, channel)) / count() < 0.0001
    FROM \`$DB\`.third_eye_chyrons"
# show + show_offset is the start of the minute the reading falls in: measured 0-59 seconds
# before `time` on every row of three sample days. A broken split of the show field fails this.
assert_query "the clip link points at the minute of the reading" "
    WITH parseDateTimeOrNull(extract(show, '_(\\\\d{8}_\\\\d{6})'), '%Y%m%d_%H%i%s', 'UTC') AS start
    SELECT countIf(dateDiff('second', start + show_offset, time) NOT BETWEEN 0 AND 59) / count() < 0.001
    FROM \`$DB\`.third_eye_chyrons WHERE start IS NOT NULL AND time >= now() - INTERVAL 60 DAY"
# A reading lasts as long as the text stays still, and on the sampled days that tops out at 46 to
# 65 seconds - the archive appears to cut readings at minute boundaries. Hours would mean the
# duration column had shifted.
assert_query "durations are seconds to a few minutes" "
    SELECT countIf(duration > 3600) = 0 FROM \`$DB\`.third_eye_chyrons"
assert_query "no chyron is empty" "
    SELECT countIf(text = '') / count() < 0.001 FROM \`$DB\`.third_eye_chyrons"
# The filtered feed is at most one chyron per channel per minute, by the archive's own description.
assert_query "the filtered feed has at most one row per channel per minute" "
    SELECT count() = uniqExact(channel, time) AND countIf(toSecond(time) != 0) = 0
    FROM \`$DB\`.third_eye_toots"
# The JSON decoding worked: no row of the filtered feed should still carry the escaped newline that
# separates a chyron's lines in the file.
assert_query "the filtered feed's escapes were decoded" "
    SELECT countIf(position(text, '\\\\n') > 0) / count() < 0.001 FROM \`$DB\`.third_eye_toots"
monitor_finish

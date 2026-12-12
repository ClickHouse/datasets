#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

T="\`$DB\`"
# Floors from the 2026-11-27 estimate, deliberately low until the first full load measures them:
# the 614 site-listed snapshots alone are ~2.7 B calendar nights and ~7 M listing rows.
assert_min_rows inside_airbnb_snapshots 6000
assert_min_rows inside_airbnb_listings 7000000
assert_min_rows inside_airbnb_calendar 2000000000
assert_min_rows inside_airbnb_reviews 20000000

# The source's own list, against the ledger. Every snapshot the live site names must be in, all
# three files, once it has had a day to be picked up - this is the check that a refusing server
# or a stalled cron cannot satisfy with a fraction of the data.
assert_query "every snapshot the live site lists is loaded, all three files" "
    SELECT count() = 0 FROM (
        SELECT s.area, s.snapshot_date, f
        FROM (SELECT area, snapshot_date FROM $T.inside_airbnb_snapshots FINAL
              WHERE source = 'site' AND seen_at < now() - INTERVAL 2 DAY) AS s
        ARRAY JOIN ['listings', 'calendar', 'reviews'] AS f
        LEFT ANTI JOIN (SELECT area, snapshot_date, file FROM $T.inside_airbnb_files FINAL
                        WHERE status IN ('loaded', 'empty')) AS l
            ON l.area = s.area AND l.snapshot_date = s.snapshot_date AND l.file = f)"
assert_query "the site's catalogue is being read (a site snapshot seen in the last 3 days)" "
    SELECT max(seen_at) > now() - INTERVAL 3 DAY FROM $T.inside_airbnb_snapshots WHERE source = 'site'"
assert_query "the newest snapshot is under 60 days old" "
    SELECT max(snapshot_date) > today() - 60 FROM $T.inside_airbnb_files WHERE status = 'loaded'"
# Inside Airbnb deletes old snapshots as well as unlinking them: of 80 Wayback-only calendars sampled
# on 2026-11-27, 25 were still there - almost none before 2020, nearly all from 2024 on. So a high
# missing rate overall is the truth, and these two checks are what tell it from a refusal written
# off as absence: a snapshot known to exist must be in, and the recent ones must mostly be.
assert_query "a known unlisted snapshot (amsterdam 2023-12-12) is loaded" "
    SELECT count() = 3 FROM $T.inside_airbnb_files FINAL
    WHERE area = 'the-netherlands/north-holland/amsterdam' AND snapshot_date = '2023-12-12' AND status = 'loaded'"
assert_query "Wayback-only files from 2024 on were mostly found on the server" "
    SELECT countIf(status = 'missing') < 0.4 * count()
    FROM $T.inside_airbnb_files FINAL
    WHERE snapshot_date >= '2024-01-01'
      AND (area, snapshot_date) IN (SELECT area, snapshot_date FROM $T.inside_airbnb_snapshots FINAL WHERE source = 'wayback')"

# The ledger against the tables, each side measured independently: the ledger's rows came from
# query_log at insert time, the tables are counted now. A difference is a unit loaded twice or
# lost (ledger-after-insert-duplicates).
for kind in listings calendar; do
    assert_query "inside_airbnb_$kind: the ledger's row total equals the table's count" "
        SELECT (SELECT sum(rows) FROM $T.inside_airbnb_files FINAL WHERE file = '$kind' AND status = 'loaded')
             = (SELECT count() FROM $T.inside_airbnb_$kind)"
    assert_query "inside_airbnb_$kind: every (area, snapshot) in the table has a ledger row" "
        SELECT count() = 0 FROM (SELECT DISTINCT area, snapshot_date FROM $T.inside_airbnb_$kind) AS t
        LEFT ANTI JOIN (SELECT area, snapshot_date FROM $T.inside_airbnb_files FINAL
                        WHERE file = '$kind' AND status = 'loaded') AS l USING (area, snapshot_date)"
done
assert_query "inside_airbnb_reviews: no more rows kept than offered" "
    SELECT (SELECT count() FROM $T.inside_airbnb_reviews)
        <= (SELECT sum(rows) FROM $T.inside_airbnb_files FINAL WHERE file = 'reviews' AND status = 'loaded')"

# Content. The calendar is the next year as seen on the snapshot date.
assert_query "calendar nights lie within the year after their snapshot" "
    SELECT countIf(date < snapshot_date - 3 OR date > snapshot_date + 420) = 0 FROM $T.inside_airbnb_calendar"
# Prices vanished from calendars in mid-2025; before that they were nearly universal. A collapse
# in the older share means the price columns stopped parsing.
assert_query "calendars before 2025 carry a price on most nights" "
    SELECT countIf(price IS NOT NULL) > 0.6 * count() FROM $T.inside_airbnb_calendar
    WHERE snapshot_date < '2025-01-01' AND snapshot_date NOT BETWEEN '2023-10-15' AND '2023-12-31'"
assert_query "calendar prices are positive and plausible" "
    SELECT countIf(price <= 0 OR price > 10000000) < 0.001 * count() FROM $T.inside_airbnb_calendar WHERE price IS NOT NULL"
assert_query "listings: ids are set and coordinates are on Earth" "
    SELECT countIf(id = 0) = 0 AND countIf(latitude IS NULL OR abs(latitude) > 90 OR abs(longitude) > 180) < 0.001 * count()
    FROM $T.inside_airbnb_listings"
assert_query "listings: most rows have a parsed price" "
    SELECT countIf(price IS NOT NULL) > 0.5 * count() FROM $T.inside_airbnb_listings"
assert_query "listings: the promoted columns agree with the raw record" "
    SELECT countIf(toUInt64OrZero(JSONExtractString(record, 'id')) != id) = 0
    FROM $T.inside_airbnb_listings WHERE snapshot_date >= today() - 120"
# A crawl of a big area runs for days after the date in its path (ireland 2026-09-17 carries a
# review of 2026-09-24), so the margin is a month, not zero.
assert_query "reviews are not dated well after the snapshot that carried them" "
    SELECT countIf(date > snapshot_date + 31) = 0 FROM $T.inside_airbnb_reviews"
monitor_finish

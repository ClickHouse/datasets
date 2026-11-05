#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_min_rows cve 400000
assert_query "every CVE identifier appears once" "
    SELECT (SELECT count() FROM \`$DB\`.cve FINAL) = (SELECT uniqExact(cve_id) FROM \`$DB\`.cve)"
assert_query "state is only ever PUBLISHED or REJECTED" "
    SELECT countIf(state NOT IN ('PUBLISHED', 'REJECTED')) = 0 FROM \`$DB\`.cve"
assert_query "the identifier parses into a plausible year and sequence" "
    SELECT countIf(cve_year < 1999 OR cve_year > toYear(now()) + 1 OR cve_sequence = 0) = 0
    FROM \`$DB\`.cve"
assert_query "the year column matches the identifier" "
    SELECT countIf(cve_year != toUInt16OrZero(splitByChar('-', cve_id)[2])) = 0 FROM \`$DB\`.cve"

# Dates. A CVE is reserved before it is published; a record with no publication date is one that
# was never published, which is what REJECTED means.
assert_query "a CVE is never published before it was reserved" "
    SELECT countIf(date_published > toDateTime64(0, 3) AND date_reserved > toDateTime64(0, 3)
                   AND date_published < date_reserved - INTERVAL 1 DAY) = 0
    FROM \`$DB\`.cve"
assert_query "published records have a publication date" "
    SELECT countIf(date_published = toDateTime64(0, 3)) = 0
    FROM \`$DB\`.cve WHERE state = 'PUBLISHED'"

# Scores. CVSS is 0 to 10 in every version, and the severity bands are fixed - except in v2,
# which defines no severity string at all.
assert_query "CVSS scores are within range" "
    SELECT countIf(cvss_score < 0 OR cvss_score > 10) = 0 FROM \`$DB\`.cve"
assert_query "severity agrees with the score it came from" "
    SELECT count() = 0 FROM \`$DB\`.cve
    WHERE cvss_severity != '' AND cvss_version != '2.0' AND cvss_severity != multiIf(
        cvss_score >= 9, 'CRITICAL', cvss_score >= 7, 'HIGH',
        cvss_score >= 4, 'MEDIUM', cvss_score > 0, 'LOW', 'NONE')"
assert_query "a score always comes with the container that supplied it" "
    SELECT countIf(cvss_score > 0 AND cvss_source = '') = 0 FROM \`$DB\`.cve"

# The child tables describe CVEs that exist, and the counts on the main table are the counts.
assert_query "every child row belongs to a CVE in the main table" "
    SELECT (SELECT count() FROM (SELECT DISTINCT cve_id FROM \`$DB\`.cve_affected
            WHERE cve_id NOT IN (SELECT cve_id FROM \`$DB\`.cve))) = 0
       AND (SELECT count() FROM (SELECT DISTINCT cve_id FROM \`$DB\`.cve_references
            WHERE cve_id NOT IN (SELECT cve_id FROM \`$DB\`.cve))) = 0
       AND (SELECT count() FROM (SELECT DISTINCT cve_id FROM \`$DB\`.cve_metrics
            WHERE cve_id NOT IN (SELECT cve_id FROM \`$DB\`.cve))) = 0"
# affected_count counts the record's affected ENTRIES while cve_affected has a row per version
# claim, so the two numbers differ by design - 658k entries become 1.35M claims. What must hold
# is that they agree about which CVEs have any affected products at all.
assert_query "every CVE that claims affected products has rows for them" "
    SELECT count() = 0 FROM (
        SELECT cve_id FROM \`$DB\`.cve WHERE affected_count > 0
          AND cve_id NOT IN (SELECT cve_id FROM \`$DB\`.cve_affected))"
# The child tables cannot shrink on a delta, and this is the measurement of it. If a CNA
# removes a product - or rejects the record outright, as happened to CVE-2026-115516 the day
# after it was published - the old child rows have nothing to replace them and survive until the
# next full populate. It is rare and it is bounded; a sharp rise means deltas have been applied
# for a long time without a reload.
assert_query "stale child rows are rare" "
    SELECT count() < 2000 FROM (
        SELECT cve_id FROM \`$DB\`.cve FINAL WHERE affected_count = 0
          AND cve_id IN (SELECT cve_id FROM \`$DB\`.cve_affected))"

# KEV. Small, entirely derived from CISA, and every entry should name a CVE we have.
assert_query "the KEV catalogue is populated" "SELECT count() > 1000 FROM \`$DB\`.cve_kev"
assert_query "every known-exploited CVE is in the catalogue" "
    SELECT count() = 0 FROM \`$DB\`.cve_kev WHERE cve_id NOT IN (SELECT cve_id FROM \`$DB\`.cve)"
assert_query "KEV due dates follow the date they were added" "
    SELECT countIf(due_date < date_added) = 0 FROM \`$DB\`.cve_kev WHERE due_date > toDate(0)"

# EPSS. One score per CVE per day, probabilities in range, and no holes in the series.
assert_query "EPSS has no duplicate score for a CVE on a day" "
    SELECT count() = 0 FROM (
        SELECT cve_id, score_date FROM \`$DB\`.cve_epss
        WHERE score_date >= today() - 30 GROUP BY cve_id, score_date HAVING count() > 1)"
assert_query "EPSS scores and percentiles are probabilities" "
    SELECT countIf(epss < 0 OR epss > 1 OR percentile < 0 OR percentile > 1) = 0
    FROM \`$DB\`.cve_epss WHERE score_date >= today() - 7"
assert_query "every EPSS day has a plausible number of scores" "
    SELECT count() = 0 FROM (
        SELECT score_date, count() AS n FROM \`$DB\`.cve_epss
        WHERE score_date >= today() - 30 GROUP BY score_date HAVING n < 100000)"

# The series should have exactly the nine holes the source itself has; a tenth means a day was
# published and not loaded.
assert_query "the EPSS series has only the nine days the source never published" "
    WITH toDate('$CVE_EPSS_FROM') AS f
    SELECT count() <= 9 FROM (
        SELECT f + number AS d FROM numbers(dateDiff('day', f, today() - 1) + 1)
        WHERE d NOT IN (SELECT DISTINCT score_date FROM \`$DB\`.cve_epss))"

log "catalogue: $(ch_query "SELECT concat(toString(countIf(state = 'PUBLISHED')), ' published, ', toString(countIf(state = 'REJECTED')), ' rejected') FROM \`$DB\`.cve FINAL")"
log "known exploited: $(ch_query "SELECT concat(toString(count()), ' CVEs, ', toString(countIf(known_ransomware_campaign_use = 'Known')), ' used by ransomware') FROM \`$DB\`.cve_kev")"
log "EPSS: $(ch_query "SELECT if(count() = 0, 'none loaded', concat(toString(uniqExact(score_date)), ' days, ', toString(min(score_date)), ' to ', toString(max(score_date)))) FROM \`$DB\`.cve_epss")"
log "CVEs whose affected rows outlived their record: $(ch_query "
    SELECT count() FROM (SELECT cve_id FROM \`$DB\`.cve FINAL WHERE affected_count = 0
        AND cve_id IN (SELECT cve_id FROM \`$DB\`.cve_affected))") (cleared by a full populate)"
log "newest CVE: $(ch_query "SELECT concat(cve_id, ' (', toString(toDate(date_published)), ')') FROM \`$DB\`.cve WHERE state = 'PUBLISHED' ORDER BY date_published DESC LIMIT 1")"

monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows frb_observations 14000000
assert_min_rows frb_series 50000
assert_min_rows frb_codes 2000
assert_min_rows frb_releases 18

# The sentinel rule, which is the whole correctness of this dataset. The Board writes -9999 for
# a missing figure and -999999 in H.4.1, and a loader that keeps them has a federal funds rate
# of minus ten thousand percent sitting in its averages. The rule is "no value unless the status
# is normal", so both directions are checked.
assert_query "no observation keeps a value the Board did not give" "
    SELECT count() = 0 FROM \`$DB\`.frb_observations WHERE status != 'A' AND value IS NOT NULL"
assert_query "normal observations have a value" "
    SELECT countIf(value IS NULL) = 0 FROM \`$DB\`.frb_observations WHERE status = 'A'"
assert_query "no sentinel survived" "
    SELECT count() = 0 FROM \`$DB\`.frb_observations WHERE value IN (-9999, -999999) AND status != 'A'"
# And the forty-nine that are real, so the rule is not quietly tightened into dropping them.
assert_query "the handful of genuine -9999 values are still here" "
    SELECT count() BETWEEN 1 AND 200 FROM \`$DB\`.frb_observations WHERE value = -9999"
assert_query "the statuses are the four the Board defines" "
    SELECT count() = 0 FROM \`$DB\`.frb_observations WHERE status NOT IN ('A', 'NA', 'ND', 'NC')"

# Every release still answers. This is the check that will fail when the Data Download Program
# is retired - the Board has announced it, in the header of every file it serves - and failing
# is the point: the dataset would otherwise go stale without anybody noticing.
assert_query "all eighteen releases loaded" "
    SELECT uniqExact(release) = 18 FROM \`$DB\`.frb_observations"
assert_query "every release has series, observations and code lists" "
    SELECT count() = 0 FROM \`$DB\`.frb_releases AS r FINAL
    WHERE r.observations = 0 OR r.series = 0
       OR r.release NOT IN (SELECT release FROM \`$DB\`.frb_codes)"
assert_query "the ledger counted what the table holds" "
    SELECT countIf(r.observations != o.n) = 0 FROM \`$DB\`.frb_releases AS r FINAL
    INNER JOIN (SELECT release, count() AS n FROM \`$DB\`.frb_observations GROUP BY release) AS o
        ON o.release = r.release"

# Freshness. H.4.1 is weekly and H.15 is daily, so a snapshot more than ten days old means the
# cron has stopped or the endpoint has.
assert_query "the daily releases are current" "
    SELECT max(date) > today() - 10 FROM \`$DB\`.frb_observations WHERE release = 'H15'"
assert_fresh frb_releases loaded_at '2 DAY'

# The numbers, against values anybody can check. The federal funds effective rate is a
# percentage per year and has been between zero and twenty-two since 1954; industrial production
# is an index on 2017 = 100.
assert_query "the federal funds rate is a percentage" "
    SELECT min(value) >= 0 AND max(value) < 25 FROM \`$DB\`.frb_observations
    WHERE series = 'RIFSPFF_N.B' AND value IS NOT NULL"
assert_query "the federal funds rate starts in July 1954" "
    SELECT min(date) = '1954-07-01' FROM \`$DB\`.frb_observations WHERE series = 'RIFSPFF_N.B'"
assert_query "industrial production is an index around 100" "
    SELECT argMax(value, date) BETWEEN 50 AND 200 FROM \`$DB\`.frb_observations
    WHERE series = 'IP.B50001.S' AND value IS NOT NULL"
assert_query "the financial accounts go back to the 1940s" "
    SELECT min(date) < '1950-01-01' FROM \`$DB\`.frb_observations WHERE release = 'Z1'"

# The dates are period ends, which is the opposite of the bls dataset and the thing that makes a
# join between them silently empty. A monthly series dated on the first of a month would mean
# the convention had changed.
assert_query "monthly observations are dated at the end of the month" "
    SELECT countIf(day(date) < 28) = 0 FROM \`$DB\`.frb_observations
    WHERE release = 'G17' AND series = 'IP.B50001.S'"

# The decoding. A series whose attributes resolve to nothing means the structure file stopped
# being read, which would leave the mnemonics unreadable without any error.
assert_query "series attributes decoded" "
    SELECT countIf(length(attrs) = 0) / count() < 0.05 FROM \`$DB\`.frb_series"
assert_query "the frequency codes resolve" "
    SELECT count() = 0 FROM \`$DB\`.frb_series AS s
    WHERE s.freq != '' AND (s.release, 'CL_FREQ', s.freq) NOT IN
        (SELECT (release, codelist, code) FROM \`$DB\`.frb_codes)"
assert_query "the federal funds series is named" "
    SELECT long_name = 'Federal funds effective rate' FROM \`$DB\`.frb_series
    WHERE series = 'RIFSPFF_N.B'"

monitor_finish

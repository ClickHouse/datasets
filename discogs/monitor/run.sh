#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows discogs_releases 17000000
assert_min_rows discogs_tracks 150000000
assert_min_rows discogs_artists 9000000
assert_min_rows discogs_labels 2000000
assert_min_rows discogs_masters 2500000
assert_query "ids are unique" "
    SELECT (SELECT count() = uniqExact(id) FROM \`$DB\`.discogs_releases)
       AND (SELECT count() = uniqExact(id) FROM \`$DB\`.discogs_artists)
       AND (SELECT count() = uniqExact(id) FROM \`$DB\`.discogs_masters)"
assert_query "every track belongs to a release" "
    SELECT count() = 0 FROM (
        SELECT release_id AS id FROM \`$DB\`.discogs_tracks LIMIT 5000000
    ) AS t LEFT ANTI JOIN \`$DB\`.discogs_releases AS r USING (id)"
assert_query "track counts agree with the tracklists" "
    SELECT abs(sum(track_count) - (SELECT count() FROM \`$DB\`.discogs_tracks)) < 1000
    FROM \`$DB\`.discogs_releases"
# Not zero: 3,839 masters of 2,608,936 - 0.15% - name a main release that is not in the dump,
# which is Discogs' own inconsistency, a release deleted after the master was written, and not
# something a load can fix. It was about 130 when this was written and each monthly dump brings
# a few hundred more, so the bound is 0.5% rather than 0.1%; a load that actually lost releases
# would miss them by whole percent.
assert_query "almost every master's main release exists" "
    SELECT count() / (SELECT count() FROM \`$DB\`.discogs_masters) < 0.005 FROM (
        SELECT main_release AS id FROM \`$DB\`.discogs_masters WHERE main_release > 0
    ) AS m LEFT ANTI JOIN \`$DB\`.discogs_releases AS r USING (id)"
assert_query "most releases carry a country and a format" "
    SELECT countIf(notEmpty(country)) / count() > 0.7 AND countIf(notEmpty(formats)) / count() > 0.9
    FROM \`$DB\`.discogs_releases"
# Both sides restricted to releases that carry a date: 2.6 M of 19 M have none at all, and counting
# those as failures to parse made the check fail at 15% when the real figure is 0.004%.
assert_query "release dates parse where they are given" "
    SELECT countIf(notEmpty(released) AND released_date IS NULL) / countIf(notEmpty(released)) < 0.001
    FROM \`$DB\`.discogs_releases"
monitor_finish

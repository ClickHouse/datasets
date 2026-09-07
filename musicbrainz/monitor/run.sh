#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows musicbrainz_artist 2000000
assert_min_rows musicbrainz_release 4000000
assert_min_rows musicbrainz_recording 30000000
assert_min_rows musicbrainz_track 40000000
assert_min_rows musicbrainz_tag 100000
# Counted from system.parts rather than system.tables, because an empty table is exactly what this is
# looking for - musicbrainz_track was created and left empty once, and a table that exists but holds
# nothing is the failure mode a table count would miss.
assert_query "all 38 tables of the export hold data" "
    SELECT count() = 38 FROM (
        SELECT table FROM system.parts
        WHERE database = '$DB' AND active AND table LIKE 'musicbrainz\\_%'
        GROUP BY table HAVING sum(rows) > 0)"
assert_query "ids are unique in the entity tables" "
    SELECT (SELECT count() = uniqExact(id) FROM \`$DB\`.musicbrainz_artist)
       AND (SELECT count() = uniqExact(id) FROM \`$DB\`.musicbrainz_release)
       AND (SELECT count() = uniqExact(id) FROM \`$DB\`.musicbrainz_recording)"
assert_query "every release points at a release group that exists" "
    SELECT count() = 0 FROM (
        SELECT release_group AS id FROM \`$DB\`.musicbrainz_release
    ) AS r LEFT ANTI JOIN \`$DB\`.musicbrainz_release_group AS g USING (id)"
assert_query "recordings of works resolve on both sides" "
    SELECT (SELECT count() = 0 FROM (
                SELECT entity0 AS id FROM \`$DB\`.musicbrainz_l_recording_work LIMIT 2000000
            ) AS l LEFT ANTI JOIN \`$DB\`.musicbrainz_recording AS r USING (id))
       AND (SELECT count() = 0 FROM (
                SELECT entity1 AS id FROM \`$DB\`.musicbrainz_l_recording_work LIMIT 2000000
            ) AS l LEFT ANTI JOIN \`$DB\`.musicbrainz_work AS w USING (id))"
assert_query "every track points at a recording that exists" "
    SELECT count() = 0 FROM (
        SELECT recording AS id FROM \`$DB\`.musicbrainz_track LIMIT 5000000
    ) AS t LEFT ANTI JOIN \`$DB\`.musicbrainz_recording AS r USING (id)"
assert_query "credit lines resolve to artists" "
    SELECT count() = 0 FROM (
        SELECT artist AS id FROM \`$DB\`.musicbrainz_artist_credit_name
    ) AS n LEFT ANTI JOIN \`$DB\`.musicbrainz_artist AS a USING (id)"
assert_query "the export is no more than two weeks old" "
    SELECT max(last_updated) > now() - INTERVAL 14 DAY FROM \`$DB\`.musicbrainz_release"
monitor_finish

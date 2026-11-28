#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

S="\`$DB\`.opensanctions_statements"
E="\`$DB\`.opensanctions_entities"
D="\`$DB\`.opensanctions_datasets"
B="(SELECT * FROM \`$DB\`.opensanctions_builds ORDER BY loaded_at DESC LIMIT 1)"

# 38,406,530 statements, 3,934,374 entities, 515 datasets on 2026-11-28.
assert_min_rows opensanctions_statements 35000000
assert_min_rows opensanctions_entities 3500000
assert_min_rows opensanctions_datasets 400

# Against OpenSanctions' own numbers, recorded from the index of the version loaded.
assert_query "entities: exactly the entity_count of the version's index" "
    SELECT (SELECT count() FROM $E) = (SELECT stated_entities FROM $B)"
assert_query "targets: exactly the target_count of the version's index" "
    SELECT (SELECT countIf(target) FROM $E) = (SELECT stated_targets FROM $B)"
assert_query "the statements describe exactly the entities" "
    SELECT (SELECT uniqExact(canonical_id) FROM $S) = (SELECT count() FROM $E)"
assert_query "the newest build's row counts are the tables'" "
    SELECT (SELECT count() FROM $S) = (SELECT statements FROM $B)
       AND (SELECT count() FROM $D) = (SELECT datasets FROM $B)"
assert_query "the catalogue was loaded with the same version" "
    SELECT (SELECT uniqExact(build_version) FROM $D) = 1
       AND (SELECT any(build_version) FROM $D) = (SELECT version FROM $B)"

# OpenSanctions republishes several times a day and the update runs daily; three days of slack.
assert_query "the newest statement was seen in the last three days" "
    SELECT max(last_seen) >= now() - INTERVAL 3 DAY FROM $S"
assert_query "the build is less than three days old" "
    SELECT (SELECT loaded_at FROM $B) >= now() - INTERVAL 3 DAY"

assert_unique opensanctions_entities id
assert_query "statement ids are unique" "
    SELECT max(c) = 1 FROM (SELECT count() AS c FROM $S GROUP BY id
                            SETTINGS max_bytes_before_external_group_by = 3000000000)"
assert_query "every source in the statements is in the catalogue" "
    SELECT count() = 0 FROM (SELECT DISTINCT dataset FROM $S) WHERE dataset NOT IN (SELECT name FROM $D)"
assert_query "every entity's datasets are in the catalogue" "
    SELECT count() = 0 FROM (SELECT DISTINCT arrayJoin(datasets) AS d FROM $E) WHERE d NOT IN (SELECT name FROM $D)"
# Read by position after a header check; a column shifted would put a date where a property
# name belongs.
assert_query "statement properties look like FollowTheMoney property names" "
    SELECT countIf(NOT match(prop, '^[a-z][A-Za-z]*\$')) = 0 FROM $S"
assert_query "first_seen is never after last_seen, and never before 2018" "
    SELECT countIf(first_seen > last_seen) = 0 AND min(first_seen) >= '2018-01-01' FROM $S"
assert_query "every entity has a schema and a caption" "
    SELECT countIf(schema = '') = 0 AND countIf(caption = '') < 100 FROM $E"
assert_query "sanctioned people and companies are both there" "
    SELECT countIf(schema = 'Person' AND target) > 500000 AND countIf(schema = 'Company' AND target) > 50000 FROM $E"
assert_query "the major sanctions lists are in the catalogue" "
    SELECT count() = 4 FROM $D WHERE name IN ('us_ofac_sdn', 'eu_fsf', 'gb_fcdo_sanctions', 'un_sc_sanctions')"

monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows wikidata_entities 110000000
assert_min_rows wikidata_terms 1500000000
assert_min_rows wikidata_sitelinks 80000000
assert_min_rows wikidata_claims 1000000000
assert_min_rows wikidata_qualifiers 200000000
assert_min_rows wikidata_references 1000000000

# Every table is one dump, replaced whole. A run that died between swaps leaves tables that
# disagree about which morning they are from, and nothing else would notice.
# Pinned to the newest dump, not to a time window: the ledger accumulates, and two dumps inside
# one window is the normal state the morning after a reload rather than a fault.
assert_query "every table comes from the same dump" "
    SELECT count() = 6 FROM \`$DB\`.wikidata_dumps FINAL
    WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.wikidata_dumps FINAL)"
assert_query "the ledger counted what the tables hold" "
    SELECT countIf(rows != actual) = 0 FROM (
        SELECT s.rows AS rows, t.total_rows AS actual
        FROM (SELECT table, rows FROM \`$DB\`.wikidata_dumps FINAL
              WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.wikidata_dumps FINAL)) AS s
        INNER JOIN (SELECT name, total_rows FROM system.tables WHERE database = '$DB') AS t
        ON s.table = t.name)"
assert_fresh wikidata_dumps generated '21 DAY'

# The entity counts are written from the dump itself, so they are an independent check on every
# other table: if the claims pass dropped a chunk, the sum stops matching.
assert_query "the claim count matches what the entities say" "
    SELECT abs(a - b) / b < 0.0001 FROM (
        SELECT (SELECT sum(statements) FROM \`$DB\`.wikidata_entities) AS a,
               (SELECT count() FROM \`$DB\`.wikidata_claims) AS b)"
assert_query "the term count matches what the entities say" "
    SELECT abs(a - b) / b < 0.0001 FROM (
        SELECT (SELECT sum(labels) + sum(descriptions) + sum(aliases) FROM \`$DB\`.wikidata_entities) AS a,
               (SELECT count() FROM \`$DB\`.wikidata_terms) AS b)"
assert_query "the sitelink count matches what the entities say" "
    SELECT abs(a - b) / b < 0.0001 FROM (
        SELECT (SELECT sum(sitelinks) FROM \`$DB\`.wikidata_entities) AS a,
               (SELECT count() FROM \`$DB\`.wikidata_sitelinks) AS b)"
# qualifier_count sums the snaks, not the keys of the qualifiers object - a qualifier property
# can carry several values and this table has a row per value. Counting keys gives 456.4 M
# against 459.4 M rows, which is close enough to pass an eyeball and not an equality.
assert_query "every qualifier belongs to a statement that claims one" "
    SELECT abs(a - b) / b < 0.0001 FROM (
        SELECT (SELECT sum(qualifier_count) FROM \`$DB\`.wikidata_claims) AS a,
               (SELECT count() FROM \`$DB\`.wikidata_qualifiers) AS b)"

# Entity identity. An id that is not Q/P/L-number means the JSON structure moved.
assert_query "every entity id is well formed" "
    SELECT countIf(NOT match(id, '^[QPL][0-9]+\$')) = 0 FROM \`$DB\`.wikidata_entities"
# latest-all.json.bz2 holds items and properties; lexemes are a separate dump and are not here.
assert_query "items and properties are both here" "
    SELECT countIf(type = 'item') > 100000000 AND countIf(type = 'property') BETWEEN 5000 AND 100000
    FROM \`$DB\`.wikidata_entities"
assert_query "Douglas Adams is Q42 and is a human" "
    SELECT count() = 1 FROM \`$DB\`.wikidata_claims
    WHERE property = 'P31' AND entity = 'Q42' AND value = 'Q5' AND rank != 'deprecated'"
# Q42 is the test for the `mul` fallback: its English label does not exist and the name lives
# under the multilingual code. Without the fallback this row is blank.
assert_query "the label of Q42 is in place" "
    SELECT label = 'Douglas Adams' FROM \`$DB\`.wikidata_entities WHERE id = 'Q42'"
assert_query "the mul fallback filled the entities that have no English label" "
    SELECT countIf(label = '') / count() < 0.16 FROM \`$DB\`.wikidata_entities"
assert_query "P31 is instance of" "
    SELECT label = 'instance of' FROM \`$DB\`.wikidata_entities WHERE id = 'P31'"

# Value decoding. These are the columns that a change in the dump's JSON would silently empty.
# L252247-F2 is a lexeme form and a legitimate entity id; so is L1-S1, a sense. E532 is an
# EntitySchema - Wikidata's fifth entity type, a ShEx schema saying what an item of some class
# should look like - and 252 statements point at one, almost all of them P12861 ("entity schema
# for class"). They are entities like any other and satisfy the same shape.
assert_query "entity-valued statements decoded to entity ids" "
    SELECT countIf(NOT match(value, '^[QPLE][0-9]+(-[FS][0-9]+)?\$')) = 0
    FROM \`$DB\`.wikidata_claims WHERE value_type = 'wikibase-entityid' AND snaktype = 'value'"
assert_query "quantities have an amount" "
    SELECT countIf(amount IS NULL) / count() < 0.001
    FROM \`$DB\`.wikidata_claims WHERE value_type = 'quantity' AND snaktype = 'value'"
# A fraction, not zero: Wikidata itself holds a few thousand coordinates outside the range -
# latitude 351, longitude -360 - which are editing errors in the source, not parsing errors here.
assert_query "coordinates are on the globe" "
    SELECT countIf(latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180)
         / count() < 0.001
    FROM \`$DB\`.wikidata_claims WHERE value_type = 'globecoordinate' AND snaktype = 'value'"
assert_query "dates carry a precision" "
    SELECT countIf(time_precision = 0) / count() < 0.00001
    FROM \`$DB\`.wikidata_claims WHERE value_type = 'time' AND snaktype = 'value'"
assert_query "only somevalue and novalue have no value" "
    SELECT countIf(snaktype = 'value' AND value = '' AND value_type != 'globecoordinate')
         / count() < 0.001 FROM \`$DB\`.wikidata_claims"
assert_query "ranks are the three Wikidata defines" "
    SELECT uniqExact(rank) = 3 AND countIf(rank = 'deprecated') > 0 FROM \`$DB\`.wikidata_claims"

# The statement index has to agree across the three snak tables, or qualifiers and references
# are attached to the wrong statements - which would look like plausible data.
assert_query "qualifiers point at statements that exist" "
    SELECT countIf(c.property = '') = 0 FROM (
        SELECT entity, statement FROM \`$DB\`.wikidata_qualifiers WHERE entity LIKE 'Q4%' LIMIT 20000) AS q
    LEFT JOIN \`$DB\`.wikidata_claims AS c ON q.entity = c.entity AND q.statement = c.statement"
assert_query "references point at statements that exist" "
    SELECT countIf(c.property = '') = 0 FROM (
        SELECT entity, statement FROM \`$DB\`.wikidata_references WHERE entity LIKE 'Q4%' LIMIT 20000) AS q
    LEFT JOIN \`$DB\`.wikidata_claims AS c ON q.entity = c.entity AND q.statement = c.statement"

# Terms and sitelinks.
assert_query "labels, descriptions and aliases are all present" "
    SELECT countIf(kind = 'label') > 100000000 AND countIf(kind = 'description') > 100000000
       AND countIf(kind = 'alias') > 10000000 FROM \`$DB\`.wikidata_terms"
assert_query "English is the most common label language" "
    SELECT argMax(language, n) = 'en' FROM (
        SELECT language, count() AS n FROM \`$DB\`.wikidata_terms WHERE kind = 'label' GROUP BY language)"
assert_query "enwiki is the biggest sitelink target" "
    SELECT argMax(site, n) = 'enwiki' FROM (
        SELECT site, count() AS n FROM \`$DB\`.wikidata_sitelinks GROUP BY site)"
assert_query "sitelink titles are in display form" "
    SELECT countIf(position(title, '_') > 0) / count() < 0.02 FROM \`$DB\`.wikidata_sitelinks"

monitor_finish

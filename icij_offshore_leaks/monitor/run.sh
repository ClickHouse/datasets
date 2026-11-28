#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

N="\`$DB\`.icij_offshore_leaks_nodes"
R="\`$DB\`.icij_offshore_leaks_relationships"
L="\`$DB\`.icij_offshore_leaks_files"
NEWEST="(SELECT max(loaded_at) FROM $L)"

# 2,017,662 nodes and 3,339,267 relationships in the export of 2026-11-26.
assert_min_rows icij_offshore_leaks_nodes 1900000
assert_min_rows icij_offshore_leaks_relationships 3200000

# Against the files' own record counts, taken by a separate read of each CSV at load time.
for spec in entity:nodes-entities.csv officer:nodes-officers.csv intermediary:nodes-intermediaries.csv \
            address:nodes-addresses.csv other:nodes-others.csv; do
    t="${spec%%:*}"; f="${spec#*:}"
    assert_query "every record of $f is a $t node" "
        SELECT (SELECT count() FROM $N WHERE node_type = '$t')
             = (SELECT rows FROM $L WHERE loaded_at = $NEWEST AND file_name = '$f')"
done
assert_query "every record of relationships.csv is loaded" "
    SELECT (SELECT count() FROM $R) = (SELECT rows FROM $L WHERE loaded_at = $NEWEST AND file_name = 'relationships.csv')"
assert_query "the newest build read all six files" "
    SELECT count() = 6 FROM $L WHERE loaded_at = $NEWEST"

assert_unique icij_offshore_leaks_nodes "node_id, node_type"
# A node id is in two files only when the graph gave it two labels: 1,139 officer-intermediaries.
assert_query "a node id repeats only as officer and intermediary" "
    SELECT count() = 0 FROM (SELECT node_id, arraySort(groupArray(node_type)) AS t FROM $N
                             GROUP BY node_id HAVING count() > 1)
    WHERE t != ['intermediary', 'officer']"
assert_query "every relationship's ends are nodes" "
    SELECT count() = 0 FROM $R
    WHERE node_id_start NOT IN (SELECT node_id FROM $N) OR node_id_end NOT IN (SELECT node_id FROM $N)"

assert_query "nodes come from all five leaks" "
    SELECT arraySort(groupUniqArray(leak)) = ['Bahamas Leaks', 'Offshore Leaks', 'Panama Papers', 'Pandora Papers', 'Paradise Papers']
    FROM $N"
# Relationships are allowed to: 518,982 of 3,339,267 have no sourceID in the export (2026-11-26),
# a sixth of them across the board - a property of the source, not a parsing fault.
assert_query "every node names its source, and most relationships do" "
    SELECT (SELECT countIf(source_id = '') FROM $N) = 0
       AND (SELECT countIf(source_id = '') / count() FROM $R) < 0.25"
# The columns are read by position; a shifted column would put a date or a country where a name
# belongs. Measured 2026-11-26: every entity and officer has a name, 97.9% of entities an
# incorporation date that parses.
assert_query "entities and officers have names" "
    SELECT countIf(name = '') < 100 FROM $N WHERE node_type IN ('entity', 'officer')"
assert_query "almost every entity has an incorporation date" "
    SELECT countIf(incorporation_date IS NOT NULL) / count() > 0.95 FROM $N WHERE node_type = 'entity'"
assert_query "country codes are ISO alpha-3" "
    SELECT countIf(NOT match(c, '^[A-Z]{3}\$')) < 100 FROM $N ARRAY JOIN country_codes AS c"
assert_query "officer_of is the commonest relationship" "
    SELECT topK(1)(rel_type)[1] = 'officer_of' FROM $R"

monitor_finish

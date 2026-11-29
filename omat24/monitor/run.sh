#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# The README's own row count for every tarball, against the table and against the archive record.
expected="$(omat24_archives | awk -v q="'" '{printf "%s(%s%s%s, %s%s%s, %s)", (NR > 1 ? ", " : ""), q, $1, q, q, $2, q, $4}')"
assert_query "all 24 tarballs are recorded as loaded" "
    SELECT count() = 24 FROM (SELECT DISTINCT split, subset FROM \`$DB\`.omat24_archives FINAL)"
assert_query "every split and subset has exactly the rows the README states" "
    SELECT countIf(t.n != e.n) = 0 AND count() = 24
    FROM (SELECT tupleElement(x, 1) AS split, tupleElement(x, 2) AS subset, tupleElement(x, 3) AS n
          FROM (SELECT arrayJoin([$expected]) AS x)) AS e
    LEFT JOIN (SELECT split, subset, count() AS n FROM \`$DB\`.omat24 GROUP BY split, subset) AS t
        USING (split, subset)"
assert_query "the archive record agrees with the table" "
    SELECT countIf(a.rows != t.n OR a.files != t.f) = 0
    FROM \`$DB\`.omat24_archives AS a FINAL
    LEFT JOIN (SELECT split, subset, count() AS n, uniqExact(source_file) AS f
               FROM \`$DB\`.omat24 GROUP BY split, subset) AS t USING (split, subset)"
assert_query "no source row is loaded twice" "
    SELECT count() = uniqExact(cityHash64(split, subset, source_file, source_row)) FROM \`$DB\`.omat24"
assert_query "every row has a 3x3 cell, six stress components and one force per atom" "
    SELECT countIf(length(cell) != 3 OR length(stress) != 6 OR length(forces) != natoms
                   OR length(positions) != natoms OR natoms = 0) = 0 FROM \`$DB\`.omat24"
assert_query "only sAlex rows lack a parent structure and a task type" "
    SELECT countIf((parent_id = '' OR task_type = '') != (subset = 'sAlex')) = 0 FROM \`$DB\`.omat24"
# The first row of the validation rattled-300-subsampled file, as the LMDB holds it.
assert_query "a known row: val rattled-300-subsampled #1 is Th6Zr6Ru6 at -138.05475538 eV" "
    SELECT count() = 1 AND any(formula) = 'Ru6Th6Zr6' AND any(energy) = -138.05475538
           AND any(sid) = 'agm001016223_ABC_9111_spg46_1_0_rattled-300-subsampled_4upfxt'
    FROM \`$DB\`.omat24
    WHERE split = 'val' AND subset = 'rattled-300-subsampled' AND source_row = 1"
monitor_finish

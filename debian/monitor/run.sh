#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows debian_packages 40000
assert_min_rows debian_files 5000000
assert_min_rows debian_lines 1000000000
assert_unique debian_packages package

# The three tables are three views of one load and have to agree.
assert_query "the package totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.debian_packages) = (SELECT count() FROM \`$DB\`.debian_lines)"
assert_query "every source package was read" "
    SELECT countIf(files = 0) = 0 FROM \`$DB\`.debian_packages"
# Line numbers are 1-based and contiguous within a file. A package fetched twice - which is what
# a duplicate listing in the index causes, and CRAN's index has fifteen - shows up here and
# nowhere else.
assert_query "line numbers are contiguous within every file" "
    SELECT count() = 0 FROM (
        SELECT package, archive, path FROM \`$DB\`.debian_lines
        GROUP BY package, archive, path HAVING max(line_number) != count()
        SETTINGS max_bytes_before_external_group_by = 8000000000)"

# Every non-native source package has upstream source and Debian packaging, and the packaging is
# only ever debian/. If a `debian` row appears outside debian/ the graft of the tarballs into one
# tree has gone wrong.
assert_query "Debian's packaging lives only in debian/" "
    SELECT countIf(archive = 'debian' AND NOT startsWith(path, 'debian/')) = 0
    FROM \`$DB\`.debian_files"
assert_query "quilt packages have both halves" "
    SELECT count() = 0 FROM (
        SELECT package FROM \`$DB\`.debian_files
        WHERE package IN (SELECT package FROM \`$DB\`.debian_packages WHERE format = '3.0 (quilt)')
        GROUP BY package HAVING uniqExactIf(archive, archive IN ('upstream', 'debian')) < 2)"
assert_query "one version per source package across the tables" "
    SELECT count() = 0 FROM (
        SELECT package FROM \`$DB\`.debian_files GROUP BY package HAVING uniqExact(version) > 1)"

log "lines by archive: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySort(x -> -x.2, groupArray((archive, n)))), ', ')
    FROM (SELECT if(startsWith(archive, 'upstream-'), 'upstream-components', archive) AS archive,
                 sum(lines) AS n
          FROM \`$DB\`.debian_files WHERE skipped = '' GROUP BY archive)")"
log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 8)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.debian_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
monitor_finish

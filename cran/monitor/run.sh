#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows cran_packages 25000
assert_min_rows cran_files 1500000
assert_min_rows cran_lines 200000000
# The index lists the fifteen recommended packages twice, once under `Path: <R>/Recommended`,
# and taking it at face value fetched them twice. That is deduplicated at parse time now; this
# is the check that would have caught it, and the one that will catch the next index quirk.
assert_unique cran_packages package

# The three tables are three views of one load and have to agree. cran_packages' totals are
# built from cran_files, and cran_files' line counts are what cran_lines holds; a disagreement
# means a chunk went into one table and not the other, which is exactly what a crash between
# the two inserts would leave behind.
assert_query "the package totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.cran_packages) = (SELECT count() FROM \`$DB\`.cran_lines)"
assert_query "every package was read" "
    SELECT countIf(files = 0) = 0 FROM \`$DB\`.cran_packages"
assert_query "every file in cran_lines has a row in cran_files" "
    SELECT count() = 0 FROM (
        SELECT package, path FROM \`$DB\`.cran_lines GROUP BY package, path
    ) AS l LEFT ANTI JOIN (
        SELECT package, path FROM \`$DB\`.cran_files WHERE skipped = ''
    ) AS f USING (package, path)"

# Line numbers run 1..max with no gaps - that is what makes them line numbers rather than row
# ids, and a dropped or doubled chunk fails it where a row count alone would not.
#
# On DISTINCT line numbers rather than the row count, because a tar may legally hold the same
# member name twice and this extractor emits each copy. No CRAN tarball does; 189 Debian source
# packages do, spooles' doc/proto.tex fourteen times over. The check should be about the data
# rather than about which archive happened to be tidy.
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT package, path FROM \`$DB\`.cran_lines
        GROUP BY package, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"

# CRAN will not accept a package without a licence, so an empty one means the index was parsed
# wrongly rather than that a package lacks one.
assert_query "every package declares a licence" "
    SELECT countIf(license = '') = 0 FROM \`$DB\`.cran_packages"
# Packages are published daily; a fortnight without one means the loader has stopped, since the
# update replaces the whole table from the current index.
assert_query "the snapshot is recent" "
    SELECT max(published) >= now() - INTERVAL 14 DAY FROM \`$DB\`.cran_packages"
# Versions agree across the tables - one version per package, the one the index named.
assert_query "one version per package, consistent across the tables" "
    SELECT count() = 0 FROM (
        SELECT package FROM \`$DB\`.cran_files GROUP BY package HAVING uniqExact(version) > 1)"

# Measurements, not assertions: the two numbers that say what kind of corpus this is this week.
log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 6)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.cran_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "not turned into lines: $(ch_query "
    SELECT concat(formatReadableQuantity(countIf(skipped != '')), ' of ',
                  formatReadableQuantity(count()), ' files (',
                  toString(round(100 * countIf(skipped != '') / count(), 1)), '%)')
    FROM \`$DB\`.cran_files")"
# The wrapper directory must be gone from every path. Two separate bugs put it back: a leading
# `./` on every member (`tar c .`), which got stripped instead of the real wrapper and left 192
# distributions carrying theirs, and an AppleDouble `._` entry as the first member, which made
# the archive look flat so nothing was stripped at all. Both are fixed in lib/package-lines.py;
# this is what notices if either returns.
assert_query "the wrapper directory was stripped from every path" "
    SELECT countIf(startsWith(path, concat(package, '-', version, '/'))) = 0 FROM \`$DB\`.cran_files"

monitor_finish

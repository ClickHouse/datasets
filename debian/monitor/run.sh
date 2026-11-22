#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows debian_packages 40000
assert_min_rows debian_files 5000000
assert_min_rows debian_lines 1000000000
# (package, version), not package. Debian's Sources index lists every source version still
# needed by a binary in the suite, so 1,527 source packages are in sid at two or three versions
# at once - acl at 2.3.2-2, 2.3.2-3 and 2.4.0-1 on the day this was written. A uniqueness check
# on the name alone is simply false about the archive, and joining on it alone double-counts:
# the first load's rollup said 12.96 billion lines against an actual 6.26 billion.
assert_unique debian_packages "package, version"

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
        SELECT package, version, archive, path FROM \`$DB\`.debian_lines
        GROUP BY package, version, archive, path HAVING max(line_number) != count()
        SETTINGS max_bytes_before_external_group_by = 8000000000)"

# Every non-native source package has upstream source and Debian packaging, and the packaging is
# only ever debian/. If a `debian` row appears outside debian/ the graft of the tarballs into one
# tree has gone wrong.
assert_query "Debian's packaging lives only in debian/" "
    SELECT countIf(archive = 'debian' AND NOT startsWith(path, 'debian/')) = 0
    FROM \`$DB\`.debian_files"
assert_query "quilt packages have both halves" "
    SELECT count() = 0 FROM (
        SELECT package, version FROM \`$DB\`.debian_files
        WHERE (package, version) IN (
            SELECT package, version FROM \`$DB\`.debian_packages WHERE format = '3.0 (quilt)')
        GROUP BY package, version
        HAVING uniqExactIf(archive, archive IN ('upstream', 'debian')) < 2)"
# Not "one version per package" - sid genuinely has several of some. What has to hold is that
# the two tables agree about which (package, version) pairs exist: every entry the index listed
# was read, and nothing was read that the index did not list.
assert_query "the index and the inventory agree on every (package, version)" "
    SELECT (SELECT uniqExact((package, version)) FROM \`$DB\`.debian_packages)
         = (SELECT uniqExact((package, version)) FROM \`$DB\`.debian_files)"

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

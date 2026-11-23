#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows cpan_distributions 40000
assert_min_rows cpan_files 1000000
assert_min_rows cpan_lines 100000000
assert_unique cpan_distributions "distribution, version"

assert_query "the distribution totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.cpan_distributions) = (SELECT count() FROM \`$DB\`.cpan_lines)"
# Bounded rather than zero. One archive in the index uses a zip compression method Python
# cannot read - extensible_report_generator_1.13, "That compression method is not supported" -
# and CPAN is old enough that another few may join it. A load that lost real content loses far
# more than a handful.
assert_query "all but a handful of distributions were read" "
    SELECT countIf(files = 0) <= 5 FROM \`$DB\`.cpan_distributions"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT distribution, version, path FROM \`$DB\`.cpan_lines
        GROUP BY distribution, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# Every distribution has a PAUSE id, because CPAN stores it under one - the uploader is part of
# the address of the file. An empty one means the path was parsed wrongly.
assert_query "every distribution has an author" "
    SELECT countIf(author = '') = 0 FROM \`$DB\`.cpan_distributions"
# The index is keyed by module and collapsed by archive here, so every distribution must have
# brought at least one module with it.
assert_query "every distribution provides at least one module" "
    SELECT countIf(empty(modules)) = 0 FROM \`$DB\`.cpan_distributions"
assert_query "the index and the inventory agree, bar the unreadable handful" "
    SELECT (SELECT uniqExact((distribution, version)) FROM \`$DB\`.cpan_distributions)
         - (SELECT uniqExact((distribution, version)) FROM \`$DB\`.cpan_files) <= 5"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 6)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.cpan_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "the most prolific authors: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((author, n))), 1, 5)), ', ')
    FROM (SELECT author, count() AS n FROM \`$DB\`.cpan_distributions GROUP BY author)")"
# The wrapper directory must be gone. Two bugs used to put it back: a leading `./` on every
# member (`tar c .`), which got stripped INSTEAD of the real wrapper and left 192
# distributions carrying theirs, and an AppleDouble `._` entry deciding the archive was flat
# so that nothing was stripped at all. Both are fixed in lib/package-lines.py.
#
# This cannot simply assert that no path begins with `<dist>-<version>/`, because SIXTEEN
# DISTRIBUTIONS GENUINELY CONTAIN A DIRECTORY OF THEIR OWN NAME - the author rolled the
# tarball from one directory up, so Statistics-R-IO-1.0002.tar.gz really holds
# Statistics-R-IO-1.0002/Statistics-R-IO-1.0002/lib/... and stripping one level correctly
# leaves one. Those are packaging mistakes preserved faithfully, not extraction mistakes.
#
# So the first check is the BUG SIGNATURE rather than the symptom: an AppleDouble entry that
# kept a prefix the real files around it lost can only come from the wrapper logic, never
# from the archive. The second bounds how many distributions are doubled, which catches a
# regression that affected many of them at once.
assert_query "no metadata entry kept a wrapper the real files lost" "
    SELECT countIf(startsWith(path, concat(distribution, '-', version, '/'))
                   AND match(path, '(^|/)\\._')) = 0 FROM \`$DB\`.cpan_files"
assert_query "only the handful of genuinely double-wrapped distributions carry their own name" "
    SELECT uniqExact(distribution) <= 30 FROM \`$DB\`.cpan_files
    WHERE startsWith(path, concat(distribution, '-', version, '/'))"
log "distributions that contain a directory of their own name: $(ch_query "
    SELECT arrayStringConcat(arraySlice(arraySort(groupUniqArray(distribution)), 1, 6), ', ')
    FROM \`$DB\`.cpan_files
    WHERE startsWith(path, concat(distribution, '-', version, '/'))")"

monitor_finish

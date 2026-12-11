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
# Line numbers start at 1 and never run past the number of rows carrying them.
#
# Not `uniqExact(line_number) = max(line_number)`, which is the exact invariant but needs a hash
# set per group: 28 million groups over six billion rows went through 7.45 GiB and died. And not
# `count() = max()` either, because a tar may legally hold the same member name more than once
# and this extractor emits each copy - 1,759 paths in 189 source packages, spooles' own
# doc/proto.tex fourteen times and one path forty-four - so every one of those would be called
# broken.
#
# min()/max()/count() are O(1) per group and catch what matters: a file whose lines were dropped
# has max() past its row count, and a file numbered from 0 or from nothing fails min(). What it
# cannot distinguish is a duplicated member from a doubled insert, which is the price of the
# archive being allowed to do the former.
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT package, version, archive, path FROM \`$DB\`.debian_lines
        GROUP BY package, version, archive, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# ...and the duplicates stay rare. Cheap, because debian_files has one row per member.
assert_query "duplicate member names stay a rounding error" "
    SELECT countIf(c > 1) < 5000 FROM (
        SELECT count() AS c FROM \`$DB\`.debian_files GROUP BY package, version, archive, path)"

# A .debian.tar.xz is supposed to hold nothing but debian/, and overwhelmingly it does: 66 files
# of 28 million, across 23 source packages, are outside it - chameleon-cursor-theme ships
# generated cursor PNGs at the top level, and dpkg-source accepted it. Bounded rather than
# forbidden, because the thing this is really guarding is the graft of three tarballs into one
# tree, and that going wrong would put thousands of files in the wrong place, not sixty-six.
assert_query "Debian's packaging is essentially all under debian/" "
    SELECT countIf(archive = 'debian' AND NOT startsWith(path, 'debian/')) < 1000
    FROM \`$DB\`.debian_files"
# Every quilt package has its Debian half. Not "both halves": 110 of them have no plain
# `upstream` archive, and both reasons are legitimate. asterisk-core-sounds' upstream arrives as
# sixteen `.orig-<component>` tarballs and no plain .orig at all; binutils-avr's 540-byte
# .orig.tar.gz is an empty stub that yields no members. The debian/ half is the one that is
# always there, and the one whose absence would mean the loader dropped an archive.
assert_query "every quilt package has its debian/ half" "
    SELECT count() = 0 FROM (
        SELECT package, version FROM \`$DB\`.debian_files
        WHERE (package, version) IN (
            SELECT package, version FROM \`$DB\`.debian_packages WHERE format = '3.0 (quilt)')
        GROUP BY package, version HAVING countIf(archive = 'debian') = 0)"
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

# THE STABLE RELEASES. Per release, because each is its own load and its own partition. The
# line-number check above is not repeated: over thirty billion rows it is a day of the writer.
assert_min_rows debian_release_packages 250000
assert_unique debian_release_packages "release, package, version"
assert_query "all eighteen stable releases are loaded" "
    SELECT uniqExact(release) = 18 FROM \`$DB\`.debian_release_packages"
assert_query "the package totals match the lines, release by release" "
    SELECT count() = 0 FROM (
        SELECT release, sum(lines) AS n FROM \`$DB\`.debian_release_packages GROUP BY release) AS p
    FULL OUTER JOIN (
        SELECT release, count() AS n FROM \`$DB\`.debian_release_lines GROUP BY release) AS l
    USING (release)
    WHERE p.n != l.n"
assert_query "the file inventory matches the lines, release by release" "
    SELECT count() = 0 FROM (
        SELECT release, sum(lines) AS n FROM \`$DB\`.debian_release_files GROUP BY release) AS f
    FULL OUTER JOIN (
        SELECT release, sum(lines) AS n FROM \`$DB\`.debian_release_packages GROUP BY release) AS p
    USING (release)
    WHERE f.n != p.n"
# Some tarballs the old indexes list are gone from archive.debian.org: bo's maelstrom, and 67 of
# potato's packages (134 of their 140 files answer 404, checked 2026-12-09). Those are allowed by
# name. Anything else read as nothing is refetched by every run (debian_release_topup), so more
# than a handful left over means a reader or the network is failing.
assert_query "nearly every source package of every release was read" "
    SELECT max(c - multiIf(release = 'potato', 67, release = 'bo', 1, 0)) < 20 FROM (
        SELECT release, countIf(files = 0) AS c FROM \`$DB\`.debian_release_packages GROUP BY release)"

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows gentoo_packages 18000
assert_min_rows gentoo_ebuilds 30000
assert_min_rows gentoo_files 120000
assert_min_rows gentoo_lines 4000000

assert_query "a package appears once" "
    SELECT count() = 0 FROM (
        SELECT category, package FROM \`$DB\`.gentoo_packages
        GROUP BY category, package HAVING count() > 1)"
assert_query "an ebuild appears once" "
    SELECT count() = 0 FROM (
        SELECT path FROM \`$DB\`.gentoo_ebuilds GROUP BY path HAVING count() > 1)"
assert_query "the file totals match the line corpus" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.gentoo_files) = (SELECT count() FROM \`$DB\`.gentoo_lines)"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT path FROM \`$DB\`.gentoo_lines
        GROUP BY path HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
assert_query "the snapshot wrapper was stripped from every path" "
    SELECT countIf(startsWith(path, 'gentoo/')) = 0 FROM \`$DB\`.gentoo_files"
# Every ebuild in gentoo_ebuilds must be a file the snapshot actually held, and every package
# must own at least one ebuild. These are the two halves of the tree agreeing.
assert_query "every ebuild row has its file in the inventory" "
    SELECT count() = 0 FROM \`$DB\`.gentoo_ebuilds AS e
    LEFT ANTI JOIN \`$DB\`.gentoo_files AS f USING (path)"
assert_query "every package has at least one ebuild" "
    SELECT countIf(ebuilds = 0) = 0 FROM \`$DB\`.gentoo_packages"
assert_query "the ebuild counts add up" "
    SELECT (SELECT sum(ebuilds) FROM \`$DB\`.gentoo_packages)
         = (SELECT count() FROM \`$DB\`.gentoo_ebuilds)"
# EAPI is mandatory in every modern ebuild and the one field that is never set by an eclass,
# so unlike SLOT or HOMEPAGE it genuinely should be present everywhere.
assert_query "every ebuild declares its EAPI" "
    SELECT countIf(eapi = '') = 0 FROM \`$DB\`.gentoo_ebuilds"
assert_query "every package has a metadata.xml in the inventory" "
    SELECT count() = 0 FROM \`$DB\`.gentoo_packages AS p
    LEFT ANTI JOIN \`$DB\`.gentoo_files AS f
    ON f.path = concat(p.category, '/', p.package, '/metadata.xml')"
# amd64 is the architecture Gentoo is actually developed on; if its stable count collapses,
# the keyword parsing has broken rather than the distribution having changed its mind.
assert_query "amd64 is stable on most of the tree" "
    SELECT countIf(has(stable_arches, 'amd64')) / count() > 0.4 FROM \`$DB\`.gentoo_packages"
assert_query "the recipes are ebuilds" "
    SELECT sumIf(lines, language = 'Ebuild') / sum(lines) > 0.2
    FROM \`$DB\`.gentoo_files WHERE skipped = '' AND language != ''"

log "architectures, by packages stable on them: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((arch, n))), 1, 8)), ', ')
    FROM (SELECT arrayJoin(stable_arches) AS arch, count() AS n
          FROM \`$DB\`.gentoo_packages GROUP BY arch)")"
log "EAPI in use: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat('EAPI ', x.1, ': ', toString(x.2)),
           arraySort(x -> x.1, groupArray((eapi, n)))), ', ')
    FROM (SELECT eapi, count() AS n FROM \`$DB\`.gentoo_ebuilds GROUP BY eapi)")"
log "maintainer-needed packages: $(ch_query "
    SELECT concat(toString(countIf(empty(maintainers))), ' of ', toString(count()),
                  ' have nobody listed in metadata.xml')
    FROM \`$DB\`.gentoo_packages")"
monitor_finish

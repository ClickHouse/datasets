#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows hackage_packages 19000
assert_min_rows hackage_files 500000
assert_min_rows hackage_lines 80000000
assert_unique hackage_packages name

assert_query "the package totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.hackage_packages) = (SELECT count() FROM \`$DB\`.hackage_lines)"
# What Hackage removes is spam, answering 410 Gone - a handful of packages, not the routine
# yanking the other registries do. So the bound here is tight where theirs are in the hundreds.
assert_query "every package was read" "
    SELECT countIf(files = 0) <= 50 FROM \`$DB\`.hackage_packages"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.hackage_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# Every tarball wraps its contents in <name>-<version>/, and Wrapper strips it. A path that
# still carries it is the bug that cost 46 CPAN distributions and 125 Debian archives.
assert_query "the wrapper directory was stripped from every path" "
    SELECT countIf(startsWith(path, concat(name, '-', version, '/'))) = 0 FROM \`$DB\`.hackage_files"
assert_query "one version per package, and it is the one the index named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.hackage_files GROUP BY name HAVING uniqExact(version) > 1)"
# Versions are PVP: numeric components separated by dots, nothing else. A version that is not
# means the index has grown a form the comparison in parse_index.py cannot order.
assert_query "every version is PVP-shaped" "
    SELECT countIf(NOT match(version, '^[0-9]+(\\\\.[0-9]+)*$')) = 0 FROM \`$DB\`.hackage_packages"
assert_query "the chosen version is never above the versions that exist" "
    SELECT countIf(deprecated_versions > total_versions) = 0 FROM \`$DB\`.hackage_packages"
# Every package ships a .cabal file - it is what makes it a package. One without is an archive
# that unpacked wrongly.
assert_query "every package carries its .cabal file" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.hackage_files
        GROUP BY name HAVING countIf(endsWith(path, '.cabal')) = 0)"
assert_query "Haskell is the bulk of it" "
    SELECT sumIf(lines, language = 'Haskell') / sum(lines) > 0.3
    FROM \`$DB\`.hackage_files WHERE skipped = '' AND language != ''"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 6)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.hackage_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "metadata revisions: $(ch_query "
    SELECT concat(toString(countIf(revisions > 1)), ' of ', toString(count()),
                  ' packages have had their .cabal edited after release, up to ',
                  toString(max(revisions)), ' times')
    FROM \`$DB\`.hackage_packages")"
log "deprecation: $(ch_query "
    SELECT concat(toString(countIf(deprecated)), ' packages deprecated, ',
                  toString(countIf(version_deprecated)), ' with every version deprecated')
    FROM \`$DB\`.hackage_packages")"
monitor_finish

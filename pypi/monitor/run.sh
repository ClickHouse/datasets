#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows pypi_projects 950000
assert_min_rows pypi_files 50000000
assert_min_rows pypi_lines 3000000000
assert_unique pypi_projects name

assert_query "the project totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.pypi_projects) = (SELECT count() FROM \`$DB\`.pypi_lines)"
# Releases do get deleted by their owners between the BigQuery snapshot and the fetch, so this
# is not zero; it is a share, and a rising one means PyPI started refusing rather than that a
# few authors tidied up.
assert_query "all but a small fraction of projects were read" "
    SELECT countIf(files = 0) / count() < 0.03 FROM \`$DB\`.pypi_projects"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.pypi_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 4000000000)"
# This cannot be a zero, for the same reason as cpan: SDISTS THAT GENUINELY CONTAIN A
# DIRECTORY OF THEIR OWN NAME. gigacolors-2.5.tar.gz really holds
# gigacolors-2.5/gigacolors-2.5/gigacolors/__init__.py - the author built the sdist from one
# directory up - and stripping one level correctly leaves one. Seven projects of 1,015,868.
#
# It is still worth bounding, because it is how a real extraction bug showed up: gorilla-llm
# is a zip named .tar.gz, written by macOS Finder, whose first file is
# `__MACOSX/._gorilla-llm-0.0.1`. Wrapper took `__MACOSX/` for the wrapper and left the real
# prefix on everything. Fixed in lib/package-lines.py by deciding on the first COMPONENT and
# only when that component is content; those rows clear at the next monthly reload.
assert_query "only a handful of projects carry their own name as a directory" "
    SELECT uniqExact(name) <= 50 FROM \`$DB\`.pypi_files
    WHERE startsWith(path, concat(name, '-', version, '/'))"
log "projects containing a directory of their own name: $(ch_query "
    SELECT arrayStringConcat(arraySlice(arraySort(groupUniqArray(name)), 1, 10), ', ')
    FROM \`$DB\`.pypi_files WHERE startsWith(path, concat(name, '-', version, '/'))")"
assert_query "one version per project, and it is the one the index named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.pypi_files GROUP BY name HAVING uniqExact(version) > 1
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# Pre-releases are only supposed to be chosen when a project has nothing else. If that share
# starts climbing, the PEP 440 selection in parse_index.py has drifted.
assert_query "pre-releases were only chosen where there was no alternative" "
    SELECT countIf(match(version, '(a|b|rc|dev|alpha|beta|pre)[0-9]*$')) / count() < 0.05
    FROM \`$DB\`.pypi_projects"
assert_query "Python is the bulk of it" "
    SELECT sumIf(lines, language = 'Python') / sum(lines) > 0.3
    FROM \`$DB\`.pypi_files WHERE skipped = '' AND language != ''"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 8)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.pypi_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "what did not become lines: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySort(x -> -x.2, groupArray((skipped, n)))), ', ')
    FROM (SELECT skipped, count() AS n FROM \`$DB\`.pypi_files WHERE skipped != '' GROUP BY skipped)")"
log "projects carrying a compiled extension: $(ch_query "
    SELECT concat(toString(uniqExact(name)), ' of ',
                  toString((SELECT count() FROM \`$DB\`.pypi_projects)))
    FROM \`$DB\`.pypi_files WHERE language IN ('C', 'C++', 'Cython', 'Fortran', 'Rust')")"
monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows go_modules 2000000
assert_min_rows go_files 100000000
assert_min_rows go_lines 5000000000
assert_unique go_modules name

assert_query "the module totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.go_modules) = (SELECT count() FROM \`$DB\`.go_lines)"
# proxy.golang.org caches on demand, and deps.dev's snapshot is up to a week old, so some
# modules will not be served. Go also allows a module to be withdrawn, which npm does not.
assert_query "all but a small fraction of modules were read" "
    SELECT countIf(files = 0) / count() < 0.06 FROM \`$DB\`.go_modules"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.go_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 8000000000)"
# A Go module zip prefixes every entry with the WHOLE module path plus @version/, which
# contains slashes. The shared Wrapper strips one component and would leave the rest; this is
# what notices if the by-name strip in fetch.py is ever replaced with it.
assert_query "the module@version prefix was stripped from every path" "
    SELECT countIf(position(path, '@') > 0 AND startsWith(path, splitByChar('/', name)[1] || '/')) = 0
    FROM \`$DB\`.go_files"
assert_query "one version per module, and it is the one the index named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.go_files GROUP BY name HAVING uniqExact(version) > 1
        SETTINGS max_bytes_before_external_group_by = 8000000000)"
assert_query "no synthetic deps.dev graph node was loaded as a module" "
    SELECT countIf(position(name, '>') > 0) = 0 FROM \`$DB\`.go_modules"
# A module path is a URL, so it must have a host-looking first component.
assert_query "every module path starts with a domain" "
    SELECT countIf(NOT match(splitByChar('/', name)[1], '\\\\.')) / count() < 0.01
    FROM \`$DB\`.go_modules"
assert_query "Go is the bulk of it" "
    SELECT sumIf(lines, language = 'Go') / sum(lines) > 0.5
    FROM \`$DB\`.go_files WHERE skipped = '' AND language != ''"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 8)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.go_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "never tagged: $(ch_query "
    SELECT concat(toString(countIf(match(version, '^v0\\\\.0\\\\.0-[0-9]{14}-'))), ' of ',
                  toString(count()), ' modules have only ever had a pseudo-version')
    FROM \`$DB\`.go_modules")"
log "the v2 migration: $(ch_query "
    SELECT concat(toString(countIf(endsWith(version, '+incompatible'))),
                  ' modules are at v2 or above without the /vN path suffix')
    FROM \`$DB\`.go_modules")"
log "biggest hosts: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((host, n))), 1, 6)), ', ')
    FROM (SELECT splitByChar('/', name)[1] AS host, count() AS n
          FROM \`$DB\`.go_modules GROUP BY host)")"
monitor_finish

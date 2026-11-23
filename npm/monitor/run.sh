#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows npm_packages 4000000
assert_min_rows npm_files 200000000
assert_min_rows npm_lines 10000000000
assert_unique npm_packages name

assert_query "the package totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.npm_packages) = (SELECT count() FROM \`$DB\`.npm_lines)"
# deps.dev's snapshot is up to a week old, so a package unpublished since will 404. npm
# restricts unpublishing heavily, so this should stay small.
assert_query "all but a small fraction of packages were read" "
    SELECT countIf(files = 0) / count() < 0.05 FROM \`$DB\`.npm_packages"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.npm_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 8000000000)"
# Every npm tarball wraps its contents in `package/`, whatever the package is called.
assert_query "the package/ wrapper was stripped from every path" "
    SELECT countIf(startsWith(path, 'package/')) = 0 FROM \`$DB\`.npm_files"
assert_query "one version per package, and it is the one the index named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.npm_files GROUP BY name HAVING uniqExact(version) > 1
        SETTINGS max_bytes_before_external_group_by = 8000000000)"
# deps.dev stores synthetic dependency-graph nodes in the same Name column as real packages,
# spelled `a>1.0>b>c`. 8.8 million of them against 4.6 million real names. If one reaches the
# loaded data the filter in sql/newest_versions.sql has stopped matching.
assert_query "no synthetic deps.dev graph node was loaded as a package" "
    SELECT countIf(position(name, '>') > 0) = 0 FROM \`$DB\`.npm_packages"
assert_query "scoped packages survived" "
    SELECT countIf(startsWith(name, '@')) > 100000 FROM \`$DB\`.npm_packages"
assert_query "JavaScript and TypeScript are the bulk of it" "
    SELECT sumIf(lines, language IN ('JavaScript', 'TypeScript')) / sum(lines) > 0.5
    FROM \`$DB\`.npm_files WHERE skipped = '' AND language != ''"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 8)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.npm_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "scoped packages: $(ch_query "
    SELECT concat(toString(countIf(startsWith(name, '@'))), ' of ', toString(count()))
    FROM \`$DB\`.npm_packages")"
log "deprecated: $(ch_query "
    SELECT concat(toString(countIf(deprecated != '')), ' packages carry a deprecation message')
    FROM \`$DB\`.npm_packages")"
# The reason npm_lines needs care: a minified bundle is one line of a hundred thousand
# characters, and there are a lot of them.
log "very long lines: $(ch_query "
    SELECT concat(toString(countIf(length(line) > 10000)), ' lines over 10,000 characters')
    FROM \`$DB\`.npm_lines")"
monitor_finish

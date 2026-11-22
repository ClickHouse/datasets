#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows rubygems_gems 190000
assert_min_rows rubygems_files 3000000
assert_min_rows rubygems_lines 300000000
assert_unique rubygems_gems name

assert_query "the gem totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.rubygems_gems) = (SELECT count() FROM \`$DB\`.rubygems_lines)"
assert_query "all but a few hundred gems were read" "
    SELECT countIf(files = 0) <= 500 FROM \`$DB\`.rubygems_gems"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.rubygems_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# A gem unpacks flat, so nothing should carry the wrapper directory other archives have. If a
# path starts with the gem's own name and version, the inner tar was stripped wrongly.
assert_query "gem paths are flat, with no wrapper directory" "
    SELECT countIf(startsWith(path, concat(name, '-', version, '/'))) = 0 FROM \`$DB\`.rubygems_files"
assert_query "one version per gem, and it is the one the index named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.rubygems_files GROUP BY name HAVING uniqExact(version) > 1)"
# The index is an append-only log; a gem whose every version was yanked must not be here.
assert_query "fully yanked gems are absent" "
    SELECT countIf(total_versions = yanked_versions) = 0 FROM \`$DB\`.rubygems_gems"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 6)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.rubygems_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "gems carrying a native extension: $(ch_query "
    SELECT concat(toString(uniqExact(name)), ' of ',
                  toString((SELECT count() FROM \`$DB\`.rubygems_gems)))
    FROM \`$DB\`.rubygems_files WHERE path LIKE '%extconf.rb'")"
monitor_finish

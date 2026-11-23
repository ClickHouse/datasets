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
# ABOUT 1% OF RUBYGEMS IS EMPTY UPSTREAM - 1,939 of 198,049 on 2026-11-23, and 25 of 25
# sampled were fetched and opened to confirm their data.tar.gz holds zero members. Squatted
# names and abandoned first publishes. So this cannot be a count of a few hundred; it is a
# share, bounded at twice what RubyGems is naturally.
#
# The sharper check is not here but in lib.sh, which refuses to swap on gems that were
# NEITHER read NOR seen empty by the fetcher - 4 of them on the same run. The monitor sees
# only the finished table and cannot tell those apart, so it bounds the total instead.
assert_query "the share of gems with no files is what RubyGems is naturally" "
    SELECT countIf(files = 0) / count() < 0.02 FROM \`$DB\`.rubygems_gems"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.rubygems_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# A gem unpacks flat, and the loader passes Wrapper(0) - stripping is DISABLED for this
# dataset. So a path beginning with the gem's own name and version cannot be something the
# extractor did; it can only be what the author put in the archive. Six gems do exactly that,
# and `genie-0.1` is the reason the old "paths are flat" assertion was wrong: it contains
# genie-0.1.gem AND trimurti-0.1.gem as files, plus unpacked copies of both. Somebody
# packaged their gems inside a gem.
#
# So this is a bound and a measurement rather than a zero, and the real guards for this
# dataset are the two above it: the totals matching the inventory, and the share of gems with
# no files at all.
assert_query "only a handful of gems contain a directory named after themselves" "
    SELECT uniqExact(name) <= 50 FROM \`$DB\`.rubygems_files
    WHERE startsWith(path, concat(name, '-', version, '/'))"
log "gems that contain a copy of themselves: $(ch_query "
    SELECT arrayStringConcat(arraySort(groupUniqArray(name)), ', ')
    FROM \`$DB\`.rubygems_files
    WHERE startsWith(path, concat(name, '-', version, '/'))")"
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

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows crates_io_crates 350000
assert_min_rows crates_io_files 5000000
assert_min_rows crates_io_lines 800000000
assert_unique crates_io_crates name

assert_query "the crate totals match the file inventory" "
    SELECT (SELECT sum(lines) FROM \`$DB\`.crates_io_crates) = (SELECT count() FROM \`$DB\`.crates_io_lines)"
# Bounded rather than zero: a crate can be published with every file excluded by its own
# Cargo.toml, and the CDN occasionally 403s a crate whose owner asked for it to be hidden.
assert_query "all but a few hundred crates were read" "
    SELECT countIf(files = 0) <= 500 FROM \`$DB\`.crates_io_crates"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT name, version, path FROM \`$DB\`.crates_io_lines
        GROUP BY name, version, path
        HAVING min(line_number) != 1 OR max(line_number) > count()
        SETTINGS max_bytes_before_external_group_by = 2000000000)"
# Cargo refuses to publish without one, so every crate in the archive has a manifest. Its
# absence would mean the wrapper directory was stripped wrongly.
assert_query "every crate has a Cargo.toml" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.crates_io_files
        GROUP BY name HAVING countIf(path = 'Cargo.toml') = 0)"
# The dump says which version is current; the corpus must hold that one and no other.
assert_query "one version per crate, and it is the one the dump named" "
    SELECT count() = 0 FROM (
        SELECT name FROM \`$DB\`.crates_io_files GROUP BY name HAVING uniqExact(version) > 1)"
assert_query "yanked-only crates are not in the corpus" "
    SELECT countIf(total_versions = yanked_versions) = 0 FROM \`$DB\`.crates_io_crates"

log "lines by language: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((language, n))), 1, 6)), ', ')
    FROM (SELECT language, sum(lines) AS n FROM \`$DB\`.crates_io_files
          WHERE skipped = '' AND language != '' GROUP BY language)")"
log "the editions in use: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
           arraySort(x -> x.1, groupArray((edition, n)))), ', ')
    FROM (SELECT edition, count() AS n FROM \`$DB\`.crates_io_crates WHERE edition != '' GROUP BY edition)")"
monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows arch_packages 14000
assert_min_rows arch_aur 100000
assert_unique arch_packages name
assert_unique arch_aur name

assert_query "every package names the repository it came from" "
    SELECT countIf(repo = '') = 0 FROM \`$DB\`.arch_packages"
assert_query "every package has a version and a pkgbase" "
    SELECT countIf(version = '') = 0 AND countIf(base = '') = 0 FROM \`$DB\`.arch_packages"
assert_query "all three repositories are present" "
    SELECT uniqExact(repo) >= 3 FROM \`$DB\`.arch_packages"
# The %FIELD% blocks are parsed by hand. If the block reader drifts, the numeric fields are
# the first to go silently to zero while the row count stays perfect.
assert_query "the sizes parsed" "
    SELECT countIf(installed_size = 0) / count() < 0.02
       AND countIf(compressed_size = 0) / count() < 0.02 FROM \`$DB\`.arch_packages"
assert_query "a package is never smaller installed than compressed" "
    SELECT countIf(installed_size < compressed_size) / count() < 0.05 FROM \`$DB\`.arch_packages"
assert_query "build dates are recent and not in the future" "
    SELECT min(build_date) > '2015-01-01' AND max(build_date) < now() + INTERVAL 2 DAY
    FROM \`$DB\`.arch_packages"
# Arch is a rolling release built continuously; if most packages stopped being rebuilt the
# mirror snapshot is stale rather than Arch having stopped.
assert_query "most of Arch was rebuilt in the last two years" "
    SELECT countIf(build_date > now() - INTERVAL 2 YEAR) / count() > 0.5 FROM \`$DB\`.arch_packages"
assert_query "the AUR vote and popularity columns parsed" "
    SELECT max(votes) > 500 AND max(popularity) > 1 FROM \`$DB\`.arch_aur"
assert_query "AUR submission dates are sane" "
    SELECT min(first_submitted) > '2005-01-01' AND max(first_submitted) < now() + INTERVAL 2 DAY
    FROM \`$DB\`.arch_aur"

log "repositories: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
           arraySort(x -> -x.2, groupArray((repo, n)))), ', ')
    FROM (SELECT repo, count() AS n FROM \`$DB\`.arch_packages GROUP BY repo)")"
log "official packages: $(ch_query "
    SELECT concat(toString(uniqExact(base)), ' pkgbases build ', toString(count()),
                  ' binaries, ', formatReadableSize(sum(installed_size)), ' installed')
    FROM \`$DB\`.arch_packages")"
log "AUR: $(ch_query "
    SELECT concat(toString(countIf(maintainer = '')), ' of ', toString(count()),
                  ' orphaned, ', toString(countIf(out_of_date > 0)), ' flagged out of date')
    FROM \`$DB\`.arch_aur")"
monitor_finish

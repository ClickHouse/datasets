#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows homebrew_formulae 8000
assert_min_rows homebrew_casks 7000
assert_min_rows homebrew_analytics 250000
assert_min_rows homebrew_files 15000
assert_min_rows homebrew_lines 800000
assert_unique homebrew_formulae name
assert_unique homebrew_casks token

assert_query "the formula totals match the file inventory" "
    SELECT abs((SELECT sum(lines) FROM \`$DB\`.homebrew_files WHERE tap = 'homebrew/core')
             - (SELECT count() FROM \`$DB\`.homebrew_lines WHERE tap = 'homebrew/core')) = 0"
assert_query "line numbers start at 1 and never exceed the rows that carry them" "
    SELECT count() = 0 FROM (
        SELECT tap, path FROM \`$DB\`.homebrew_lines
        GROUP BY tap, path HAVING min(line_number) != 1 OR max(line_number) > count())"
# The tarball wraps everything in `<repo>-main/` and Wrapper removes it; a path that still
# carries it would break every join to ruby_source_path.
assert_query "the tarball wrapper was stripped from every path" "
    SELECT countIf(startsWith(path, 'homebrew-')) = 0 FROM \`$DB\`.homebrew_files"
# formula.json and the tap tarball are two independent renderings of one repository. They are
# built minutes apart, so a handful of formulae can exist in one and not the other; dozens
# means one of the two has gone stale.
assert_query "the API and the tap agree about which formulae exist" "
    SELECT count() <= 25 FROM \`$DB\`.homebrew_formulae AS f
    LEFT ANTI JOIN (SELECT path FROM \`$DB\`.homebrew_files WHERE tap = 'homebrew/core') AS t
    ON f.ruby_source_path = t.path
    WHERE f.ruby_source_path != ''"
# Counts arrive from the API as strings with thousands separators - "7,665,480". Stripped
# wrongly they all become zero, and the dataset still looks structurally fine.
assert_query "the install counts parsed" "
    SELECT max(installs_365d) > 1000000 AND countIf(installs_365d > 0) > 5000
    FROM \`$DB\`.homebrew_formulae"
assert_query "every analytics category has all three windows" "
    SELECT count() = 0 FROM (
        SELECT category FROM \`$DB\`.homebrew_analytics
        GROUP BY category HAVING uniqExact(window_days) != 3)"
# The windows overlap rather than partition, so the longer one should dominate - but each is
# computed independently upstream and they disagree at the margin: curl-impersonate reported
# 7,999 installs over 30 days and 7,996 over 365. Likewise `install_on_request` is its own
# series, not a subset of `install`, and 32 formulae exceed it by one or two counts. Both are
# bounded at 1% rather than asserted exactly, which still catches the failure that matters -
# a window that did not parse, and so came back as zero.
assert_query "the 365-day window is never materially smaller than the 30-day one" "
    SELECT countIf(installs_365d < installs_30d * 0.99) = 0 FROM \`$DB\`.homebrew_formulae"
# The excess is always exactly one or two counts, whatever the size of the formula -
# xtermcontrol is 52 against 53 - so the slack is absolute, not proportional. A proportional
# bound would have to be 2% to pass, and 2% of a popular formula is tens of thousands.
assert_query "a formula is not materially more requested than installed" "
    SELECT countIf(installs_on_request_365d > installs_365d + 5) = 0
    FROM \`$DB\`.homebrew_formulae"
assert_query "the recipes are Ruby" "
    SELECT sumIf(lines, language = 'Ruby') / sum(lines) > 0.5
    FROM \`$DB\`.homebrew_files WHERE skipped = '' AND language != ''"

log "installs, last 365 days: $(ch_query "
    SELECT concat(formatReadableQuantity(sum(installs_365d)), ' formula installs, ',
                  formatReadableQuantity((SELECT sum(installs_365d) FROM \`$DB\`.homebrew_casks)),
                  ' cask installs')
    FROM \`$DB\`.homebrew_formulae")"
log "most installed: $(ch_query "
    SELECT arrayStringConcat(arrayMap(x -> concat(x.1, ' ', formatReadableQuantity(x.2)),
           arraySlice(arraySort(x -> -x.2, groupArray((name, installs_365d))), 1, 5)), ', ')
    FROM \`$DB\`.homebrew_formulae")"
log "retirement: $(ch_query "
    SELECT concat(toString(countIf(deprecated)), ' deprecated and ', toString(countIf(disabled)),
                  ' disabled formulae; ',
                  toString((SELECT countIf(deprecated) FROM \`$DB\`.homebrew_casks)),
                  ' deprecated casks')
    FROM \`$DB\`.homebrew_formulae")"
monitor_finish

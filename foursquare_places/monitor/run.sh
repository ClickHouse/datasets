#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows foursquare_places 100000000
assert_min_rows foursquare_categories 1000
# NOT "is the release recent", because it cannot be again. Foursquare withdrew the data from
# s3://fsq-os-places-us-east-1/ - the bucket now holds LICENSE.txt and NOTICE.txt and nothing
# else - and the Source Cooperative mirror this loader reads stopped at 2025-02-06. Asking for
# a release from the last ninety days would fail every run from here on and say nothing.
#
# What is still worth knowing is whether we hold the newest release the mirror carries. If the
# data starts flowing again, or the mirror gains a release, this goes red and asks to be run.
source "$DATASET_DIR/lib.sh"
newest="$(fsq_latest_release)"
if [ -n "$newest" ]; then
    assert_query "the loaded release is the newest the mirror carries" \
        "SELECT '$(state_get release 1970-01-01)' = '$newest'"
else
    warn "the mirror listed no releases; cannot tell whether $(state_get release unknown) is current"
fi
monitor_finish

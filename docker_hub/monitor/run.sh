#!/usr/bin/env bash
# runner: inline
# Health of the Docker Hub collector. The spool files are inserted every five minutes, so fifteen
# minutes without a new row means the collector or the insert loop has stopped.
#
# The rates are from the first test runs (2026-12-05): the feed shows about 60 new updates a
# minute, the live tag reads write thousands of tag rows an hour, and layers and repositories
# arrive by the hundred. The thresholds are a tenth of that or less - they catch a stopped stream,
# not a quiet hour.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
T="\`$DB\`"

assert_fresh docker_hub_updates observed_at '15 MINUTE'
assert_fresh docker_hub_tags first_seen_at '15 MINUTE'
assert_fresh docker_hub_collector period_end '15 MINUTE'
assert_query "at least 300 feed updates in the last hour" \
    "SELECT count() >= 300 FROM $T.docker_hub_updates WHERE observed_at >= now() - INTERVAL 1 HOUR"
assert_query "at least 300 live tag rows in the last hour" \
    "SELECT count() >= 300 FROM $T.docker_hub_tags WHERE first_seen_at >= now() - INTERVAL 1 HOUR AND via = 'live'"
assert_query "at least 50 image layer rows in the last hour" \
    "SELECT count() >= 50 FROM $T.docker_hub_layers WHERE observed_at >= now() - INTERVAL 1 HOUR"
assert_query "at least 100 repository rows in the last day" \
    "SELECT count() >= 100 FROM $T.docker_hub_repositories WHERE fetched_at >= now() - INTERVAL 1 DAY"

# The collector's own account of the last hour.
assert_query "no more than 10 HTTP 429s in the last hour (the pacing is wrong if Docker Hub refuses)" \
    "SELECT sum(http_429) <= 10 FROM $T.docker_hub_collector WHERE period_end >= now() - INTERVAL 1 HOUR"
assert_query "under 5% of requests failed in the last hour" \
    "SELECT sum(errors) < 0.05 * greatest(1, sum(arraySum(mapValues(requests))))
     FROM $T.docker_hub_collector WHERE period_end >= now() - INTERVAL 1 HOUR"
assert_query "the feed lost sight of under 10 minutes of pushes in the last hour" \
    "SELECT sum(feed_gap_seconds) < 600 FROM $T.docker_hub_collector WHERE period_end >= now() - INTERVAL 1 HOUR"
assert_query "the live tag queue is keeping up (under 5,000 repositories waiting)" \
    "SELECT argMax(queued['tags'], period_end) < 5000 FROM $T.docker_hub_collector WHERE period_end >= now() - INTERVAL 1 HOUR"

# Spool files update/run.sh could not insert for an hour; they hold rows the tables do not.
bad="$(find "$STATE_DIR/update/spool" -name '*.bad' 2>/dev/null | wc -l)"
if [ "$bad" -eq 0 ]; then monitor_ok "no spool file set aside as uninsertable"
else monitor_fail "$bad spool file(s) in $STATE_DIR/update/spool could not be inserted (*.bad)"; fi

# Invariants.
assert_query "every repository name is namespace/name" \
    "SELECT countIf(position(repo, '/') = 0) = 0 FROM $T.docker_hub_updates WHERE observed_at >= now() - INTERVAL 1 DAY"
assert_query "no update is dated after it was observed (clock sanity)" \
    "SELECT countIf(updated_at > observed_at + INTERVAL 5 MINUTE) = 0 FROM $T.docker_hub_updates WHERE observed_at >= now() - INTERVAL 1 DAY"
monitor_finish

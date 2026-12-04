#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen record (Zenodo 3862987, MD5-checked at download), so every count is exact.
t() { echo "\`$DB\`.docker_hub_2020_$1"; }
assert_query "images: the dump's 3,364,529 rows" "SELECT count() = 3364529 FROM $(t images)"
assert_query "tags: the dump's 30,896,696 rows" "SELECT count() = 30896696 FROM $(t tags)"
assert_query "builds: the dump's 2,952,148 rows" "SELECT count() = 2952148 FROM $(t builds)"
assert_query "dockerfiles: the dump's 1,920,195 rows" "SELECT count() = 1920195 FROM $(t dockerfiles)"
assert_query "users: the dump's 1,273,336 rows" "SELECT count() = 1273336 FROM $(t users)"
assert_query "repositories: the dump's 378,615 rows" "SELECT count() = 378615 FROM $(t repositories)"
assert_query "commits: the dump's 23,376,349 rows" "SELECT count() = 23376349 FROM $(t commits)"
assert_query "changed_files: the dump's 124,192,028 rows" "SELECT count() = 124192028 FROM $(t changed_files)"
assert_query "github_users: the dump's 144,294 rows" "SELECT count() = 144294 FROM $(t github_users)"
assert_query "bitbucket_users: the dump's 2,601 rows" "SELECT count() = 2601 FROM $(t bitbucket_users)"

# The source's keys stay keys.
assert_query "image_name is unique" "SELECT uniqExact(image_name) = count() FROM $(t images)"
assert_query "tag ids are unique" "SELECT uniqExact(id) = count() FROM $(t tags)"
assert_query "repo_id is unique" "SELECT uniqExact(repo_id) = count() FROM $(t repositories)"
assert_query "commit ids are unique" "SELECT uniqExact(commit_id) = count() FROM $(t commits)"

# The id arrays came out of jsonb through JSONExtract, which turns JSON of the wrong shape into an
# empty or zeroed value without an error, so their totals are checked against the source as measured
# before the load. The source's own lists are not complete: images.tags misses 273 tag rows and
# images.builds 146 builds - rows of an existing image that its list does not name. Every id listed
# is distinct and is a row of the table it points into.
assert_query "images.tags lists 30,896,423 distinct tag ids, all of them tag rows" "
    SELECT sum(length(tags)) = 30896423 AND uniqExactArray(tags) = 30896423
       AND (SELECT countIf(id IN (SELECT arrayJoin(tags) FROM $(t images))) FROM $(t tags)) = 30896423
    FROM $(t images)"
assert_query "images.builds lists 2,952,002 distinct build ids" "
    SELECT sum(length(builds)) = 2952002 AND uniqExactArray(builds) = 2952002 FROM $(t images)"
assert_query "repositories.commits lists every commit exactly once" "
    SELECT sum(length(commits)) = 23376349 AND uniqExactArray(commits) = 23376349 FROM $(t repositories)"
assert_query "commits.changed_files lists every changed file exactly once" "
    SELECT sum(length(changed_files)) = 124192028 AND uniqExactArray(changed_files) = 124192028
    FROM $(t commits)"
assert_query "every tag and build belongs to an image" "
    SELECT (SELECT countIf(image_name NOT IN (SELECT image_name FROM $(t images))) FROM $(t tags)) = 0
       AND (SELECT countIf(image_name NOT IN (SELECT image_name FROM $(t images))) FROM $(t builds)) = 0"

# A timestamp that failed to parse would sit at the epoch or at the load time. Docker Hub's first
# repository is from 2013-04-30 and the crawl ended on 2020-05-03.
assert_query "image dates are inside 2013-04-30 .. 2020-05-03" "
    SELECT min(created_at) >= '2013-04-30' AND max(updated_at) < '2020-05-04' FROM $(t images)"
# Git dates are what the committer's clock said: 281 commits are in 1970 (280 of them at the epoch
# itself, git's bogus zero date) and 5 are after the crawl, up to 2030.
assert_query "281 commits are dated 1970, as in the source" "
    SELECT countIf(toYear(committer_committed_at) = 1970) = 281 FROM $(t commits)"

monitor_finish

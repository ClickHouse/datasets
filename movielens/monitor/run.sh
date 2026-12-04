#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The counts each release's README states, which the loader never sees - it checks against the
# files' line counts, and this against what GroupLens says the files hold. They agree for every
# release (2026-12-03). ml-1m's README says "approximately 3,900 movies"; movies.dat has 3,883,
# and the genome counts are not in any README - they are 1,128 tags times the films scored.
expect() { # expect <table> <release> <rows>
    assert_query "$1: $2 has $(printf "%'d" "$3") rows" \
        "SELECT count() = $3 FROM \`$DB\`.\`$1\` WHERE release = '$2'"
}
expect movielens_ratings ml-100k           100000
expect movielens_ratings ml-1m            1000209
expect movielens_ratings ml-10m          10000054
expect movielens_ratings ml-20m          20000263
expect movielens_ratings ml-25m          25000095
expect movielens_ratings ml-32m          32000204
expect movielens_ratings ml-latest       33832162
expect movielens_ratings ml-latest-small   100836
expect movielens_tags ml-10m            95580
expect movielens_tags ml-20m           465564
expect movielens_tags ml-25m          1093360
expect movielens_tags ml-32m          2000072
expect movielens_tags ml-latest       2328315
expect movielens_tags ml-latest-small    3683
expect movielens_movies ml-100k          1682
expect movielens_movies ml-1m            3883
expect movielens_movies ml-10m          10681
expect movielens_movies ml-20m          27278
expect movielens_movies ml-25m          62423
expect movielens_movies ml-32m          87585
expect movielens_movies ml-latest       86537
expect movielens_movies ml-latest-small  9742
expect movielens_users ml-100k  943
expect movielens_users ml-1m   6040
for r in ml-20m ml-25m ml-32m ml-latest ml-latest-small; do
    assert_query "movielens_links: $r has a link for every film" "
        SELECT (SELECT count() FROM \`$DB\`.movielens_links WHERE release = '$r')
             = (SELECT count() FROM \`$DB\`.movielens_movies WHERE release = '$r')"
done
for r in ml-20m ml-25m ml-latest; do
    expect movielens_genome_tags "$r" 1128
    # The genome is dense: every scored film has all 1,128 scores.
    assert_query "movielens_genome_scores: $r scores every genome tag for every film it scores" "
        SELECT count() = 1128 * uniqExact(movie_id) AND uniqExact(tag_id) = 1128
        FROM \`$DB\`.movielens_genome_scores WHERE release = '$r'"
done
expect movielens_genome_scores ml-20m    11709768
expect movielens_genome_scores ml-25m    15584448
expect movielens_genome_scores ml-latest 18472128

assert_query "the ratings hold eight releases" "SELECT uniqExact(release) = 8 FROM \`$DB\`.movielens_ratings"

# Whole stars in the two oldest releases, half stars from ml-10m on: a 0.5 in ml-1m, or a 4.25
# anywhere, means a column was read as the wrong one.
assert_query "ml-100k and ml-1m ratings are whole stars, 1 to 5" "
    SELECT countIf(rating NOT IN (1, 2, 3, 4, 5)) = 0
    FROM \`$DB\`.movielens_ratings WHERE release IN ('ml-100k', 'ml-1m')"
assert_query "later ratings are half stars, 0.5 to 5" "
    SELECT countIf(rating * 2 != round(rating * 2) OR rating < 0.5 OR rating > 5) = 0
    FROM \`$DB\`.movielens_ratings WHERE release NOT IN ('ml-100k', 'ml-1m')"
assert_query "every later release has half stars" "
    SELECT countIf(c = 0) = 0 FROM (
        SELECT release, countIf(rating != floor(rating)) AS c FROM \`$DB\`.movielens_ratings
        WHERE release NOT IN ('ml-100k', 'ml-1m') GROUP BY release)"

# One rating per user and film, which every README implies and every release keeps.
assert_query "one rating per (release, user, film)" "
    SELECT count() = uniqExact(release, user_id, movie_id) FROM \`$DB\`.movielens_ratings"

# MovieLens began in 1995 and the newest archive was cut in October 2023.
assert_query "rating times fall between 1995 and the end of 2023" "
    SELECT min(timestamp) >= '1995-01-01' AND max(timestamp) < '2024-01-01' FROM \`$DB\`.movielens_ratings"
assert_query "every rated film is in the release's movies" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT release, movie_id FROM \`$DB\`.movielens_ratings
        WHERE (release, movie_id) NOT IN (SELECT release, movie_id FROM \`$DB\`.movielens_movies))"

# ml-100k's split files: u1..u5 are a five-fold split (each rating in exactly one test set and
# four base sets), ua and ub hold out ten ratings per user.
assert_query "ml-100k: every rating is in u1..u5 once as test and four times as base" "
    SELECT countIf(length(arrayFilter(s -> match(s, '^u[1-5][.]test\$'), splits)) != 1
                OR length(arrayFilter(s -> match(s, '^u[1-5][.]base\$'), splits)) != 4) = 0
    FROM \`$DB\`.movielens_ratings WHERE release = 'ml-100k'"
assert_query "ml-100k: ua.test and ub.test hold ten ratings per user" "
    SELECT countIf(a != 10 OR b != 10) = 0 FROM (
        SELECT user_id, countIf(has(splits, 'ua.test')) AS a, countIf(has(splits, 'ub.test')) AS b
        FROM \`$DB\`.movielens_ratings WHERE release = 'ml-100k' GROUP BY user_id)"
assert_query "only ml-100k has splits" "
    SELECT countIf(notEmpty(splits)) = 0 FROM \`$DB\`.movielens_ratings WHERE release != 'ml-100k'"

# The Latin-1 files decoded: ml-1m's movies.dat has 62 bytes over 127, all accented letters.
assert_query "ml-1m titles were decoded from Latin-1" "
    SELECT countIf(isValidUTF8(title) = 0) = 0 AND countIf(title LIKE '%é%') > 0
    FROM \`$DB\`.movielens_movies WHERE release = 'ml-1m'"
assert_query "nearly every title carries a plausible year" "
    SELECT countIf(year IS NULL) < count() / 50 AND min(year) >= 1874 AND max(year) <= 2023
    FROM \`$DB\`.movielens_movies"
assert_query "Toy Story is film 1 from ml-1m on" "
    SELECT countIf(movie_id = 1 AND name = 'Toy Story' AND year = 1995) = 7
    FROM \`$DB\`.movielens_movies WHERE release != 'ml-100k'"
assert_query "ml-1m demographics decode to its README's codes" "
    SELECT countIf(age_range = '' OR occupation = '' OR occupation_code IS NULL) = 0
    FROM \`$DB\`.movielens_users WHERE release = 'ml-1m'"

assert_query "movielens_trailers: 25,623 trailers, one per film" "
    SELECT count() = 25623 AND uniqExact(movie_id) = 25623 FROM \`$DB\`.movielens_trailers"
assert_query "movielens_trailers: every id is an 11-character YouTube id" "
    SELECT countIf(NOT match(youtube_id, '^[A-Za-z0-9_-]{11}\$')) = 0 FROM \`$DB\`.movielens_trailers"
assert_query "movielens_trailers: every film is one of ml-20m's" "
    SELECT countIf(movie_id NOT IN (SELECT movie_id FROM \`$DB\`.movielens_movies WHERE release = 'ml-20m')) = 0
    FROM \`$DB\`.movielens_trailers"

monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "the query set is the published hundred thousand" \
    "SELECT count() = 100000 FROM \`$DB\`.dino10b_queries"
assert_query "the training split is the published 99 million" \
    "SELECT count() = 99000000 FROM \`$DB\`.dino10b_train"
assert_query "ground truth covers all sixteen scales, ten neighbours a query" \
    "SELECT count() = 16000000 AND uniqExact(subset) = 16 AND max(rank) = 10
     FROM \`$DB\`.dino10b_ground_truth"
# arraySort, because groupUniqArray returns its elements in hash order - the sixteen scales
# were all present and the comparison still failed.
assert_query "the scales are the sixteen the benchmark publishes" \
    "SELECT arraySort(groupUniqArray(subset)) = [100000, 200000, 500000, 1000000, 2000000, 5000000,
                                      10000000, 20000000, 50000000, 100000000, 200000000,
                                      500000000, 1000000000, 2000000000, 5000000000,
                                      10000000000]
     FROM \`$DB\`.dino10b_ground_truth"

# Every vector is 1024 bytes. A truncated download or a misaligned chunk would show here
# before it showed anywhere else, so it is checked on a sample of each table rather than not
# at all - length() on ten billion arrays is not a daily question.
for t in dino10b_queries dino10b_train; do
    assert_query "$t vectors are 1024 dimensions" \
        "SELECT min(length(vector)) = 1024 AND max(length(vector)) = 1024 FROM \`$DB\`.\`$t\`"
done
assert_query "base vectors are 1024 dimensions" \
    "SELECT min(length(vector)) = 1024 AND max(length(vector)) = 1024
     FROM (SELECT vector FROM \`$DB\`.dino10b_vectors LIMIT 2000000)"

# The ids are positional and the subsets are prefixes of them, so a gap or an overlap between
# two chunks would quietly make every ground-truth answer wrong. The ledger knows where each
# chunk was told to start; this checks it against where the previous one ended.
assert_query "the chunks tile the id space with no gap and no overlap" \
    "SELECT countIf(first_id != expected) = 0 FROM (
        SELECT first_id, sum(vectors) OVER (ORDER BY first_id ROWS BETWEEN UNBOUNDED PRECEDING
                                            AND 1 PRECEDING) AS expected
        FROM \`$DB\`.dino10b_files FINAL
        WHERE target = 'dino10b_vectors')"
assert_query "the base table holds what the ledger loaded" \
    "SELECT (SELECT count() FROM \`$DB\`.dino10b_vectors)
          = (SELECT sum(vectors) FROM \`$DB\`.dino10b_files FINAL WHERE target = 'dino10b_vectors')"
assert_query "ids are dense from zero" \
    "SELECT max(id) + 1 = count() FROM \`$DB\`.dino10b_vectors"

# The point of the dataset: the published answers must be the answers. Brute force over the
# smallest subset is a hundred thousand vectors, which is cheap, and if the ids, the byte
# order or the distance metric were wrong this would not agree.
assert_query "brute force over the first 100,000 reproduces the published ground truth" \
    "WITH truth AS (
         SELECT query_id,
                arrayMap(x -> x.2, arraySort(groupArray((rank, neighbour)))) AS theirs
         FROM \`$DB\`.dino10b_ground_truth
         WHERE subset = 100000 AND query_id < 20
         GROUP BY query_id),
     mine AS (
         SELECT q.id AS query_id,
                arrayMap(x -> x.2,
                         arraySlice(arraySort(groupArray((L2Distance(v.vector, q.vector), v.id))), 1, 10)) AS ours
         FROM \`$DB\`.dino10b_vectors AS v, \`$DB\`.dino10b_queries AS q
         WHERE v.id < 100000 AND q.id < 20
         GROUP BY query_id)
     SELECT count() = 20 AND countIf(ours != theirs) = 0
     FROM mine INNER JOIN truth USING (query_id)"
monitor_finish

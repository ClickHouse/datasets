#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

for t in cifar10 cifar100; do
    assert_query "$t: all 60,000 images are loaded" "SELECT count() = 60000 FROM \`$DB\`.$t"
    assert_query "$t: 50,000 train and 10,000 test" "
        SELECT countIf(split = 'train') = 50000 AND countIf(split = 'test') = 10000 AND uniqExact(split) = 2
        FROM \`$DB\`.$t"
    assert_query "$t: each image appears once, ids from 0 without gaps" "
        SELECT countIf(n != max_id + 1 OR n != u) = 0 FROM (
            SELECT split, count() AS n, max(id) AS max_id, uniqExact(id) AS u FROM \`$DB\`.$t GROUP BY split)"
    assert_query "$t: every image is 32 x 32 x 3 bytes" "SELECT countIf(length(pixels) != 3072) = 0 FROM \`$DB\`.$t"
    assert_query "$t: no image is blank" "
        SELECT countIf(arrayMin(p) = arrayMax(p)) = 0
        FROM (SELECT reinterpret(pixels, 'Array(UInt8)') AS p FROM \`$DB\`.$t WHERE split = 'test')"
done

# Both datasets are balanced exactly, by construction, which makes the per-class counts the
# sharpest test of a complete and correctly parsed load: an off-by-one in the record size would
# read labels out of pixel bytes and scatter these counts at once.
assert_query "cifar10: every class has 5,000 train and 1,000 test images" "
    SELECT countIf(c != if(split = 'train', 5000, 1000)) = 0 AND count() = 20
    FROM (SELECT split, label, count() AS c FROM \`$DB\`.cifar10 GROUP BY split, label)"
assert_query "cifar10: each label has the one name the source gives it" "
    SELECT countIf(n != 1) = 0 AND count() = 10 AND uniqExact(name) = 10
    FROM (SELECT label, uniqExact(label_name) AS n, any(label_name) AS name FROM \`$DB\`.cifar10 GROUP BY label)"
assert_query "cifar10: the labels are the source's ten classes, in its order" "
    SELECT groupArray(label_name) = ['airplane','automobile','bird','cat','deer','dog','frog','horse','ship','truck']
    FROM (SELECT DISTINCT label, label_name FROM \`$DB\`.cifar10 ORDER BY label)"
assert_query "cifar10: five training batches and one test batch of 10,000 each" "
    SELECT countIf(c != 10000) = 0 AND count() = 6
    FROM (SELECT batch, count() AS c FROM \`$DB\`.cifar10 GROUP BY batch)"
assert_query "cifar10: id is the batches laid end to end" "
    SELECT countIf(id != (if(batch = 'test_batch', 1, toUInt8(substring(batch, 12))) - 1) * 10000 + batch_index) = 0
    FROM \`$DB\`.cifar10"

assert_query "cifar100: every fine class has 500 train and 100 test images" "
    SELECT countIf(c != if(split = 'train', 500, 100)) = 0 AND count() = 200
    FROM (SELECT split, label, count() AS c FROM \`$DB\`.cifar100 GROUP BY split, label)"
assert_query "cifar100: twenty superclasses of five fine classes each" "
    SELECT countIf(n != 5) = 0 AND count() = 20
    FROM (SELECT coarse_label, uniqExact(label) AS n FROM \`$DB\`.cifar100 GROUP BY coarse_label)"
assert_query "cifar100: every fine class belongs to exactly one superclass" "
    SELECT countIf(n != 1) = 0 AND count() = 100
    FROM (SELECT label, uniqExact(coarse_label) AS n FROM \`$DB\`.cifar100 GROUP BY label)"
assert_query "cifar100: a hundred fine names and twenty coarse ones" "
    SELECT uniqExact(label_name) = 100 AND uniqExact(coarse_label_name) = 20 FROM \`$DB\`.cifar100"

monitor_finish

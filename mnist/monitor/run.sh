#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Exact sizes. None of these datasets changes, so any other number is a loader fault.
assert_query "mnist: 60,000 training and 10,000 test digits" "
    SELECT countIf(split = 'train') = 60000 AND countIf(split = 'test') = 10000 AND count() = 70000 FROM \`$DB\`.mnist"
assert_query "qmnist: 60,000 and 60,000" "
    SELECT countIf(split = 'train') = 60000 AND countIf(split = 'test') = 60000 AND count() = 120000 FROM \`$DB\`.qmnist"
assert_query "xnist: all 402,953 NIST digits" "SELECT count() = 402953 FROM \`$DB\`.xnist"
for t in fashion_mnist kmnist; do
    assert_query "$t: 6,000 and 1,000 of each of ten classes" "
        SELECT countIf(tr = 6000 AND te = 1000) = 10 AND count() = 10
        FROM (SELECT label, countIf(split = 'train') AS tr, countIf(split = 'test') AS te
              FROM \`$DB\`.$t GROUP BY label)"
done
assert_query "kuzushiji49: 232,365 training and 38,547 test images in 49 classes" "
    SELECT countIf(split = 'train') = 232365 AND countIf(split = 'test') = 38547 AND uniqExact(label) = 49
    FROM \`$DB\`.kuzushiji49"
assert_query "kuzushiji_kanji: all 140,424 PNGs of the archive" "SELECT count() = 140424 FROM \`$DB\`.kuzushiji_kanji"
assert_query "kuzushiji_kanji: 3,832 classes" "SELECT uniqExact(codepoint) = 3832 FROM \`$DB\`.kuzushiji_kanji"
assert_query "kuzushiji_kanji: every image named once" "
    SELECT uniqExact(codepoint, file) = count() FROM \`$DB\`.kuzushiji_kanji"
# The six split sizes from the EMNIST paper, train + test.
assert_query "emnist: each split is the size the paper gives" "
    SELECT groupArray((split_name, c)) = [('balanced', 131600), ('byclass', 814255), ('bymerge', 814255),
                                          ('digits', 280000), ('letters', 145600), ('mnist', 70000)]
    FROM (SELECT split_name, count() AS c FROM \`$DB\`.emnist GROUP BY split_name ORDER BY split_name)"
assert_query "emnist: the class counts are 62, 47, 47, 26, 10, 10" "
    SELECT groupArray((split_name, n)) = [('balanced', 47), ('byclass', 62), ('bymerge', 47), ('digits', 10), ('letters', 26), ('mnist', 10)]
    FROM (SELECT split_name, uniqExact(label) AS n FROM \`$DB\`.emnist GROUP BY split_name ORDER BY split_name)"

# The ids are positions in the source files, so they are 0 .. n-1 with nothing missing.
for t in mnist qmnist fashion_mnist kmnist kuzushiji49; do
    assert_query "$t: ids are 0 to n - 1 in every split" "
        SELECT count() = 0 FROM (SELECT split, min(id) AS lo, max(id) AS hi, uniqExact(id) AS u, count() AS c
                                 FROM \`$DB\`.$t GROUP BY split HAVING lo != 0 OR hi != c - 1 OR u != c)"
done
assert_query "xnist: ids are 0 to n - 1" "SELECT min(id) = 0 AND max(id) = count() - 1 AND uniqExact(id) = count() FROM \`$DB\`.xnist"

# The labels are in range. A label past the class map would have failed the conversion, but the
# table is what readers see.
assert_query "the digit tables hold digits" "
    SELECT (SELECT max(label) FROM \`$DB\`.mnist) = 9 AND (SELECT max(label) FROM \`$DB\`.qmnist) = 9
       AND (SELECT max(label) FROM \`$DB\`.xnist) = 9"
# NIST's class code is the hex ASCII code written as a decimal number: 30 for '0' (0x30).
assert_query "qmnist and xnist: the NIST class code is 30 + the digit" "
    SELECT (SELECT countIf(nist_class != 30 + label) FROM \`$DB\`.qmnist) = 0
       AND (SELECT countIf(nist_class != 30 + label) FROM \`$DB\`.xnist) = 0"

# The provenance join is the thing this dataset adds to MNIST, so it is checked from both sides:
# MNIST's labels and QMNIST's agree digit for digit, and both point at an xnist digit of that class.
assert_query "mnist and qmnist agree on every label and every writer" "
    SELECT count() = 70000 FROM \`$DB\`.mnist AS m
    INNER JOIN \`$DB\`.qmnist AS q ON q.split = m.split AND q.id = m.id
    WHERE q.label = m.label AND q.writer_id = m.writer_id AND q.nist_index = m.nist_index"
assert_query "every qmnist digit is an xnist digit of the same class and writer" "
    SELECT count() = 120000 FROM \`$DB\`.qmnist AS q
    INNER JOIN \`$DB\`.xnist AS x ON x.id = q.nist_index
    WHERE x.label = q.label AND x.writer_id = q.writer_id"
assert_query "no writer is on both sides of MNIST's split" "
    SELECT count() = 0 FROM (SELECT writer_id FROM \`$DB\`.mnist GROUP BY writer_id HAVING uniqExact(split) > 1)"
# MNIST's test set is two blocks: ids 0-4,999 all by students (series 4), 5,000-9,999 by staff
# but for one. Samples of the test set depend on it, so the README states it; this keeps it true.
assert_query "mnist: the test set's first half is students, the second staff but one" "
    SELECT countIf(id < 5000 AND hsf_series = 4) = 5000 AND countIf(id >= 5000 AND hsf_series = 4) = 1
    FROM \`$DB\`.mnist WHERE split = 'test'"
assert_query "xnist: three duplicates, each pointing at a digit of its own class" "
    SELECT count() = 3 FROM \`$DB\`.xnist AS d INNER JOIN \`$DB\`.xnist AS o ON o.id = d.duplicate_of
    WHERE d.duplicate_of IS NOT NULL AND o.label = d.label"

# String, not FixedString, so the size is a check rather than a type.
for t in mnist qmnist xnist fashion_mnist kmnist kuzushiji49 emnist; do
    assert_query "$t: every image is 784 bytes" "SELECT countIf(length(pixels) != 784) = 0 FROM \`$DB\`.$t"
done
assert_query "kuzushiji_kanji: every image is 4,096 bytes" "SELECT countIf(length(pixels) != 4096) = 0 FROM \`$DB\`.kuzushiji_kanji"

# The pixels: every image has ink, and none is solid. An all-zero image is a misaligned read -
# except for the ones the sources really do contain, which are pinned by count: one in
# kuzushiji49 (test 14953) and 28 in kuzushiji_kanji, so a decoding fault cannot hide among them.
blank_count() { # <table> <pixels per image> -> SQL for (blank, solid)
    printf "SELECT countIf(n = 0) AS blank, countIf(n = %s) AS solid FROM (SELECT arrayCount(p -> p > 0, reinterpret(pixels, 'Array(UInt8)')) AS n FROM \`%s\`.%s)" "$2" "$DB" "$1"
}
for t in mnist qmnist xnist fashion_mnist kmnist emnist; do
    assert_query "$t: no blank or solid images" "SELECT blank = 0 AND solid = 0 FROM ($(blank_count "$t" 784))"
done
assert_query "kuzushiji49: one blank image, test 14953, and nothing solid" "
    SELECT (SELECT groupArray((split, id)) FROM \`$DB\`.kuzushiji49
            WHERE arrayCount(p -> p > 0, reinterpret(pixels, 'Array(UInt8)')) = 0) = [('test', 14953)]
       AND (SELECT countIf(arrayCount(p -> p > 0, reinterpret(pixels, 'Array(UInt8)')) = 784) FROM \`$DB\`.kuzushiji49) = 0"
assert_query "kuzushiji_kanji: the source's 28 blank images and nothing solid" "
    SELECT blank = 28 AND solid = 0 FROM ($(blank_count kuzushiji_kanji 4096))"
# MNIST centres each digit's centre of mass in the 28 x 28 field, which is a check on orientation
# and layout both: a transposed or shifted read moves it. Mean x and y of the ink, per table.
for t in mnist emnist; do
    assert_query "$t: the ink is centred" "
        SELECT abs(avg(cx) - 13.5) < 1 AND abs(avg(cy) - 13.5) < 1 FROM (
            SELECT reinterpret(pixels, 'Array(UInt8)') AS p,
                   arraySum(arrayMap((v, i) -> v * ((i - 1) % 28), p, arrayEnumerate(p))) / arraySum(p) AS cx,
                   arraySum(arrayMap((v, i) -> v * intDiv(i - 1, 28), p, arrayEnumerate(p))) / arraySum(p) AS cy
            FROM \`$DB\`.$t)"
done
# EMNIST is stored transposed and turned upright on load. Its 'mnist' split is drawn from the same
# NIST digits as MNIST, so an upright 1 is tall and narrow in both: the ink's spread in y must
# exceed its spread in x. Transposed, it would be the other way round.
assert_query "emnist: upright - a 1 is taller than it is wide" "
    SELECT avg(sy) > 1.5 * avg(sx) FROM (
        SELECT reinterpret(pixels, 'Array(UInt8)') AS p,
               arrayMap(i -> (i - 1) % 28, arrayEnumerate(p)) AS xs,
               arrayMap(i -> intDiv(i - 1, 28), arrayEnumerate(p)) AS ys,
               arraySum(p) AS m,
               arraySum(arrayMap((v, x) -> v * x, p, xs)) / m AS cx,
               arraySum(arrayMap((v, y) -> v * y, p, ys)) / m AS cy,
               sqrt(arraySum(arrayMap((v, x) -> v * (x - cx) * (x - cx), p, xs)) / m) AS sx,
               sqrt(arraySum(arrayMap((v, y) -> v * (y - cy) * (y - cy), p, ys)) / m) AS sy
        FROM \`$DB\`.emnist WHERE split_name = 'digits' AND chars = '1')"

monitor_finish

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every source is static, so every count is exact: the number each dataset documents, per file.
# A table is replaced whole, so a count that is off means a load swapped in something wrong.
counts() { # counts <table> <column> <value>:<rows> ...
    local t="$1" c="$2" cond="0" kv; shift 2
    for kv in "$@"; do cond+=" OR ($c = '${kv%%:*}' AND n = ${kv##*:})"; done
    assert_query "$t has the documented rows per $c" "
        SELECT count() = $# AND countIf($cond) = $#
        FROM (SELECT $c, count() AS n FROM \`$DB\`.$t GROUP BY $c)"
}
total() { assert_query "$1 has $(printf "%'d" "$2") rows" "SELECT count() = $2 FROM \`$DB\`.$1"; }

counts uci_iris file iris.data:150 bezdekIris.data:150
total uci_wine 178
total uci_breast_cancer_wisconsin 569
counts uci_adult file adult.data:32561 adult.test:16281
total uci_covertype 581012
total uci_higgs 11000000
total uci_susy 5000000
counts uci_kddcup99 file kddcup.data:4898431 kddcup.data_10_percent:494021 corrected:311029
total uci_mushroom 8124
total uci_spambase 4601
total uci_letter_recognition 20000
total uci_abalone 4177
total uci_car_evaluation 1728
counts uci_wine_quality color red:1599 white:4898
counts uci_bank_marketing file bank-full.csv:45211 bank.csv:4521
counts uci_bank_marketing_additional file bank-additional-full.csv:41188 bank-additional.csv:4119
counts uci_poker_hand file poker-hand-training-true.data:25010 poker-hand-testing.data:1000000
counts uci_optical_handwriting file optdigits.tra:3823 optdigits.tes:1797
counts uci_pen_handwriting file pendigits.tra:7494 pendigits.tes:3498
counts uci_auto_mpg file auto-mpg.data:398 auto-mpg.data-original:406
counts uci_heart_disease site cleveland:303 hungarian:294 switzerland:123 va:200

# `row` is the line order of the source, and the splits of HIGGS, SUSY and Covertype are defined
# by it. One reading thread is what makes it so; this catches a load that numbered in parallel.
for t in uci_higgs uci_susy uci_covertype; do
    assert_query "$t numbers its rows 1 to N, once each" "
        SELECT min(row) = 1 AND max(row) = count() AND uniqExact(row) = count() FROM \`$DB\`.$t"
done
assert_query "HIGGS's first row is the file's first line" "
    SELECT label = 1 AND lepton_pt = toFloat32(0.869293212890625) FROM \`$DB\`.uci_higgs WHERE row = 1"

# The two iris files differ in exactly the two flowers Bezdek et al. corrected.
assert_query "the iris files differ in rows 35 and 38 only" "
    SELECT groupArray(row) = [35, 38] FROM (
        SELECT row FROM \`$DB\`.uci_iris GROUP BY row
        HAVING uniqExact(tuple(sepal_length, sepal_width, petal_length, petal_width, class)) > 1 ORDER BY row)"

# Class balances the sources document - the cheapest test that the label column is the label.
assert_query "iris has 50 of each species" "
    SELECT count() = 3 AND min(c) = 100 AND max(c) = 100 FROM (SELECT class, count() AS c FROM \`$DB\`.uci_iris GROUP BY class)"
assert_query "WDBC has 212 malignant, 357 benign" "
    SELECT countIf(diagnosis = 'M') = 212 AND countIf(diagnosis = 'B') = 357 FROM \`$DB\`.uci_breast_cancer_wisconsin"
assert_query "mushroom has 4,208 edible, 3,916 poisonous" "
    SELECT countIf(class = 'e') = 4208 AND countIf(class = 'p') = 3916 FROM \`$DB\`.uci_mushroom"
assert_query "spambase has 1,813 spam" "SELECT countIf(is_spam = 1) = 1813 FROM \`$DB\`.uci_spambase"
assert_query "Covertype's class counts are covtype.info's" "
    SELECT groupArray(c) = [211840, 283301, 35754, 2747, 9493, 17367, 20510]
    FROM (SELECT cover_type, count() AS c FROM \`$DB\`.uci_covertype GROUP BY cover_type ORDER BY cover_type)"

# The defects the loader repairs, or records, stay repaired.
assert_query "adult's labels agree across the two files" "
    SELECT uniqExact(income) = 2 AND countIf(income NOT IN ('<=50K', '>50K')) = 0 FROM \`$DB\`.uci_adult"
assert_query "adult's missing values are NULL, not '?'" "
    SELECT countIf(workclass = '?' OR occupation = '?' OR native_country = '?') = 0
       AND countIf(isNull(workclass)) > 0 FROM \`$DB\`.uci_adult"
assert_query "every KDD label has lost its full stop" "SELECT countIf(endsWith(label, '.')) = 0 FROM \`$DB\`.uci_kddcup99"
assert_query "only the test set has attacks without a category" "
    SELECT countIf(attack_category = '' AND file != 'corrected') = 0 AND countIf(attack_category = '') = 18729
    FROM \`$DB\`.uci_kddcup99"
assert_query "Covertype is one-hot" "
    SELECT countIf(arraySum(wilderness_area_onehot) != 1 OR arraySum(soil_type_onehot) != 1
                OR length(wilderness_area_onehot) != 4 OR length(soil_type_onehot) != 40) = 0 FROM \`$DB\`.uci_covertype"
assert_query "the handwriting tables have their full arrays" "
    SELECT (SELECT countIf(length(pixels) != 64 OR arrayMax(pixels) > 16) FROM \`$DB\`.uci_optical_handwriting) = 0
       AND (SELECT countIf(length(x) != 8 OR length(y) != 8 OR arrayMax(x) > 100 OR arrayMax(y) > 100) FROM \`$DB\`.uci_pen_handwriting) = 0"
assert_query "Auto MPG's missing values are where the files have them" "
    SELECT countIf(file = 'auto-mpg.data' AND isNull(horsepower)) = 6
       AND countIf(file = 'auto-mpg.data-original' AND isNull(mpg)) = 8 FROM \`$DB\`.uci_auto_mpg"
assert_query "poker hands have five cards" "
    SELECT countIf(length(suits) != 5 OR length(ranks) != 5 OR arrayMax(ranks) > 13 OR arrayMax(suits) > 4) = 0
    FROM \`$DB\`.uci_poker_hand"

# The catalogue: every dataset once, every one with a licence, and the tables here all CC BY 4.0.
assert_query "the catalogue lists at least 600 datasets, each once" "
    SELECT count() >= 600 AND uniqExact(id) = count() FROM \`$DB\`.uci_datasets"
assert_query "every catalogued dataset has a licence" "SELECT countIf(licence = '') = 0 FROM \`$DB\`.uci_datasets"
assert_query "every dataset loaded here is CC BY 4.0" "
    SELECT count() = 20 AND countIf(licence_url = 'https://creativecommons.org/licenses/by/4.0/legalcode') = 20
    FROM \`$DB\`.uci_datasets WHERE id IN (1, 2, 9, 17, 19, 31, 45, 53, 59, 73, 80, 81, 94, 109, 130, 158, 186, 222, 279, 280)"
assert_query "the catalogue's variable lists arrived" "
    SELECT sum(length(variables)) > 20000 FROM \`$DB\`.uci_datasets"

monitor_finish

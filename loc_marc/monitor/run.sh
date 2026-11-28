#!/usr/bin/env bash
# runner: inline
# A frozen snapshot, so every count here is exact rather than a floor: anything else means a
# table was rebuilt from a different listing or lost a part.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

for t in loc_marc_bibliographic loc_marc_authorities loc_marc_classification; do
    assert_query "$t matches its ledger" "
        SELECT (SELECT sum(records) FROM \`$DB\`.loc_marc_files FINAL WHERE target = '$t')
             = (SELECT count() FROM \`$DB\`.\`$t\`)"
done
assert_query "all 103 files of the 2016 retrospective are loaded" "
    SELECT count() = 103 FROM \`$DB\`.loc_marc_files FINAL"
assert_query "every collection is present" "
    SELECT arraySort(groupUniqArray(collection)) = ['BooksAll', 'Computer.Files', 'Maps', 'Music', 'Serials', 'Visual.Materials']
    FROM \`$DB\`.loc_marc_bibliographic"
assert_query "names and subjects are present" "
    SELECT arraySort(groupUniqArray(collection)) = ['Names', 'Subjects'] FROM \`$DB\`.loc_marc_authorities"
assert_query "malformed records are a rounding error" "
    SELECT sum(malformed) <= sum(records) / 10000 FROM \`$DB\`.loc_marc_files FINAL"

# The typed columns come out of `fields`; a parser regression would empty them without failing.
assert_query "bibliographic records have titles" "
    SELECT countIf(title != '') / count() > 0.99 FROM \`$DB\`.loc_marc_bibliographic"
assert_query "bibliographic records have an LCCN" "
    SELECT countIf(lccn != '') / count() > 0.95 FROM \`$DB\`.loc_marc_bibliographic"
assert_query "008 was read at the right offsets" "
    SELECT countIf(language = 'eng') / count() > 0.4 AND countIf(year BETWEEN 1450 AND 2017) / count() > 0.9
    FROM \`$DB\`.loc_marc_bibliographic WHERE collection = 'BooksAll'"
assert_query "books carry ISBNs" "
    SELECT countIf(notEmpty(isbn)) / count() > 0.2 FROM \`$DB\`.loc_marc_bibliographic WHERE collection = 'BooksAll'"
# control_number is 001 with the padding stripped. Eleven Maps records end their 001 with a stray
# subfield delimiter (0x1F), which the parser strips as whitespace and `fields` keeps as sent.
assert_query "the main columns agree with the record" "
    SELECT countIf(trimBoth(replaceAll(arrayFirst(f -> f.tag = '001', fields).subfields[1].value, '\\x1F', ''))
                   != control_number) = 0
    FROM \`$DB\`.loc_marc_bibliographic WHERE collection = 'Maps'"
assert_query "the 2016 snapshot ends in 2016" "
    SELECT max(latest_transaction) BETWEEN '2016-01-01' AND '2017-12-31' FROM \`$DB\`.loc_marc_bibliographic"
assert_query "authorities have headings" "
    SELECT countIf(heading != '') / count() > 0.99 FROM \`$DB\`.loc_marc_authorities WHERE record_status NOT IN ('d', 's', 'x')"
# LC gives a pseudonym its own heading and links the real name as a 5XX "see also", so Clemens is
# in see_also, and the Cyrillic, Hebrew and Chinese forms of Twain are in see_from.
assert_query "Mark Twain is a name authority, linked to Clemens, with variants in other scripts" "
    SELECT count() = 1 FROM \`$DB\`.loc_marc_authorities
    WHERE collection = 'Names' AND heading = 'Twain, Mark, 1835-1910'
      AND has(see_also, 'Clemens, Samuel Langhorne, 1835-1910') AND has(see_from, 'Твен, Марк, 1835-1910')"
assert_query "classification records have class numbers" "
    SELECT countIf(class_number != '') / count() > 0.9 FROM \`$DB\`.loc_marc_classification"

monitor_finish

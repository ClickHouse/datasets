#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows cia_documents 900000

assert_query "document ids are unique" "
    SELECT count() = uniqExact(doc_id) FROM \`$DB\`.cia_documents"
assert_query "every document has an Archive item and a title" "
    SELECT countIf(identifier = '') = 0 AND countIf(title = '') / count() < 0.01
    FROM \`$DB\`.cia_documents"

# The collection is Cold War intelligence: the dated documents cluster in the second half of
# the twentieth century, and about a third carry no usable date at all.
assert_query "dated documents fall in the Cold War and after" "
    SELECT countIf(doc_date < '1940-01-01' OR doc_date > today()) / count() < 0.02
    FROM \`$DB\`.cia_documents WHERE doc_date > '1900-01-01'"
assert_query "the title prefix was stripped" "
    SELECT countIf(startsWith(title, 'CIA Reading Room')) = 0 FROM \`$DB\`.cia_documents"

# The text is a separate, much slower backfill, so this only checks that what is there is
# consistent rather than that it is complete.
assert_query "text rows point at documents that exist" "
    SELECT countIf(d.doc_id = '') / count() < 0.001 FROM (
        SELECT doc_id FROM \`$DB\`.cia_document_text LIMIT 100000) AS t
    LEFT JOIN \`$DB\`.cia_documents AS d ON d.doc_id = t.doc_id"
# lengthUTF8, not length. `chars` is a character count and these documents are full of
# typographic quotes and accented names, so 44,104 of the first 48,494 rows have more bytes
# than characters. The data was right the whole time.
assert_query "the recorded length matches the text" "
    SELECT countIf(chars != lengthUTF8(text)) = 0 FROM (
        SELECT chars, text FROM \`$DB\`.cia_document_text LIMIT 100000)"

monitor_finish

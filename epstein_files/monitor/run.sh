#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows epstein_files 150000
assert_min_rows epstein_files_sources 1

assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.epstein_files)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.epstein_files_sources FINAL WHERE repo = 'svetfm/epstein-fbi-files')"
assert_query "every page the converter produced became a row" "
    SELECT countIf(pages != rows_loaded) = 0 FROM \`$DB\`.epstein_files_sources FINAL WHERE repo = 'svetfm/epstein-fbi-files'"
# The source is a git repository whose main branch moves. The load pins a commit, and a table
# built from two different commits would be two different OCRs of the same scans.
assert_query "every row comes from one pinned revision" "
    SELECT uniqExact(revision) = 1 AND countIf(length(revision) != 40) = 0
    FROM \`$DB\`.epstein_files_sources FINAL WHERE repo = 'svetfm/epstein-fbi-files'"

# IDENTITY. A page is cited as (bates_number, page) and that has to be unique, or a citation
# points at two different things.
assert_query "a page appears once" "
    SELECT count() = uniqExact((bates_number, page)) FROM \`$DB\`.epstein_files"
assert_query "every page has a citation and a page number" "
    SELECT countIf(bates_number = '') = 0 AND countIf(page = 0) = 0 FROM \`$DB\`.epstein_files"
assert_query "most pages carry a Bates stamp rather than a title" "
    SELECT countIf(match(bates_number, '^EFTA[0-9]+$')) / count() > 0.9 FROM \`$DB\`.epstein_files"

# The quality of the OCR, which is the single most important property of this table and the
# thing a reader must not be allowed to forget. It is bimodal: a large block of pages produced
# nothing at all, and a large block is near-perfect. If either disappeared, the corpus would
# have been re-OCR'd and every query written against it would mean something different.
assert_query "confidence is a probability" "
    SELECT min(ocr_confidence) >= 0 AND max(ocr_confidence) <= 1 FROM \`$DB\`.epstein_files"
assert_query "a substantial minority of pages are blank" "
    SELECT countIf(text = '') / count() BETWEEN 0.001 AND 0.2 FROM \`$DB\`.epstein_files"
assert_query "the corpus is bimodal: both unreadable and clean pages are present" "
    SELECT countIf(ocr_confidence = 0) > 0 AND countIf(ocr_confidence > 0.9) > 0
    FROM \`$DB\`.epstein_files"
assert_query "a zero-confidence page has no text" "
    SELECT countIf(ocr_confidence = 0 AND length(text) > 0) / count() < 0.05
    FROM \`$DB\`.epstein_files"

# Shape. Documents average about 25 pages; a page number beyond its document's own count would
# mean the page markers and the declared count disagree.
assert_query "page numbers do not exceed the document's page count" "
    SELECT countIf(page > page_count AND page_count > 0) / count() < 0.01 FROM \`$DB\`.epstein_files"
assert_query "there are several thousand documents" "
    SELECT uniqExact(bates_number) BETWEEN 5000 AND 20000 FROM \`$DB\`.epstein_files"
assert_query "the readable pages carry real text" "
    SELECT avg(length(text)) > 500 FROM \`$DB\`.epstein_files WHERE ocr_confidence > 0.9"

# The House Oversight release, a second source with a ledger row of its own.
assert_min_rows epstein_files_house_oversight 25800
assert_query "House Oversight: the table holds what its ledger row says" "
    SELECT (SELECT count() FROM \`$DB\`.epstein_files_house_oversight)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.epstein_files_sources FINAL WHERE repo = 'teyler/epstein-files-20k')"
assert_query "House Oversight: a file appears once per stamp and folder" "
    SELECT count() = uniqExact(bates_number, source) FROM \`$DB\`.epstein_files_house_oversight"
assert_query "House Oversight: every row carries a HOUSE_OVERSIGHT stamp in the release's range" "
    SELECT countIf(NOT match(bates_number, '^HOUSE_OVERSIGHT_[0-9]{6}$')) = 0
       AND min(bates_number) = 'HOUSE_OVERSIGHT_010477' AND max(bates_number) = 'HOUSE_OVERSIGHT_033600'
    FROM \`$DB\`.epstein_files_house_oversight"
assert_query "House Oversight: both folders, mostly images" "
    SELECT countIf(source = 'IMAGES') = 22903 AND countIf(source = 'TEXT') = 2897 FROM \`$DB\`.epstein_files_house_oversight"
assert_query "the two productions share no stamp" "
    SELECT count() = 0 FROM \`$DB\`.epstein_files WHERE bates_number LIKE 'HOUSE_OVERSIGHT%'"

monitor_finish

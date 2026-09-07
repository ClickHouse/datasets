#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows crossref_works 1000000
assert_min_rows crossref_references 10000000
assert_fresh crossref_works indexed '3 DAY'
assert_query "every work has a DOI with a prefix" "
    SELECT countIf(NOT startsWith(doi, '10.')) = 0 FROM \`$DB\`.crossref_works"
assert_query "no duplicate DOIs after replacement" "
    SELECT count() = uniqExact(doi) FROM \`$DB\`.crossref_works FINAL"
assert_query "most works are typed and have a title" "
    SELECT countIf(empty(type) OR empty(title)) / count() < 0.05 FROM \`$DB\`.crossref_works"
assert_query "a third of references resolve to a DOI" "
    SELECT countIf(notEmpty(ref_doi)) / count() > 0.3 FROM \`$DB\`.crossref_references"
assert_query "references belong to works that are loaded" "
    SELECT count() = 0 FROM (
        SELECT doi FROM \`$DB\`.crossref_references LIMIT 100000
    ) AS r LEFT ANTI JOIN \`$DB\`.crossref_works AS w USING (doi)"
monitor_finish

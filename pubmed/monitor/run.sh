#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows pubmed 35000000
assert_min_rows pubmed_references 500000000
assert_min_rows pubmed_files 1300

# The ledger counts rows inserted; the table counts PMIDs kept. NCBI reissues a citation
# whenever anything about it changes and the update files carry the whole record again, so the
# same PMID arrives many times over a year and the Replacing engine keeps one. The table is
# therefore smaller than the ledger's sum, and by a margin that grows all year.
assert_query "the table holds no more than the ledger inserted" "
    WITH (SELECT count() FROM \`$DB\`.pubmed FINAL) AS tbl,
         (SELECT sum(records_loaded) FROM \`$DB\`.pubmed_files FINAL) AS ledger
    SELECT tbl > 0 AND tbl <= ledger"
assert_query "a file is loaded once" "
    SELECT count() = uniqExact(file) FROM \`$DB\`.pubmed_files FINAL"
assert_query "every file that was read put its citations in" "
    SELECT countIf(records_loaded != citations) = 0 FROM \`$DB\`.pubmed_files FINAL"

# Not assert_unique, which counts rows: this table keeps every revision NCBI has issued, so a
# PMID appears as many times as the record has changed. What has to hold is that replacement
# collapses them to exactly one row each.
assert_query "replacement collapses revisions to one row per PMID" "
    SELECT (SELECT count() FROM \`$DB\`.pubmed FINAL) = (SELECT uniqExact(pmid) FROM \`$DB\`.pubmed)"

# In some language. 11.6% of PubMed was not published in English, and for those `title` is NLM's
# bracketed translation - which for a few tens of thousands of records NLM never made, leaving
# ArticleTitle empty in the source and the only title in VernacularTitle. A check on `title`
# alone reads that as missing data; it is the opposite, a title we would have thrown away.
assert_query "every citation has a title in some language" "
    SELECT countIf(empty(title) AND empty(vernacular_title) AND deleted = 0) / count() < 0.001
    FROM \`$DB\`.pubmed FINAL"

# MeSH is what makes a record MEDLINE rather than merely PubMed, so the two should agree: an
# indexed record carries headings and an unindexed one does not. Not absolutely - a citation
# can be indexed and have its headings arrive later - so this is a rate.
assert_query "MeSH headings belong to the MEDLINE-indexed records" "
    SELECT countIf(status = 'MEDLINE' AND length(mesh.ui) = 0) / countIf(status = 'MEDLINE') < 0.05
    FROM \`$DB\`.pubmed WHERE deleted = 0"

# The references are a graph between PubMed ids, which is only true if the ids resolve. Sampled
# rather than joined whole: this table is heading for a billion rows.
assert_query "references point at citations that are here" "
    SELECT countIf(p.pmid = 0) / count() < 0.1 FROM (
        SELECT ref_pmid FROM \`$DB\`.pubmed_references WHERE ref_pmid > 0 LIMIT 200000) AS r
    LEFT JOIN (SELECT pmid FROM \`$DB\`.pubmed) AS p ON p.pmid = r.ref_pmid"

# Dates. PubDate is coerced from text that is not always a date, so the test is that the
# coercion did not invent anything: nothing before the first volumes NLM holds, nothing ahead
# of the next year's issues.
assert_query "publication dates are inside the record's own range" "
    SELECT countIf(pub_date > today() + INTERVAL 2 YEAR) = 0
       AND countIf(pub_date < toDate32('1750-01-01') AND pub_date != toDate32('1970-01-01')) = 0
    FROM \`$DB\`.pubmed"

monitor_finish

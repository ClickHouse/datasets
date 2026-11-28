#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The newest swap of each table, which is what the table should hold.
LATEST="SELECT table_name, argMax(build, swapped_at) AS build, argMax(rows, swapped_at) AS rows,
               argMax(files, swapped_at) AS files, max(swapped_at) AS last_swap
        FROM \`$DB\`.uspto_patents_builds GROUP BY table_name"

# Every table this directory defines has been built, and holds exactly what its last swap put in.
# The table's own count is one side and the staging count recorded at the swap the other; they can
# only differ if something wrote to the table outside the loader, or a swap half-happened.
for f in "$DATASET_DIR"/uspto_patents_*.sql; do
    t="$(basename "$f" .sql)"
    case "$t" in uspto_patents_files|uspto_patents_builds) continue ;; esac
    assert_query "$t holds what its last swap put in" "
        SELECT (SELECT count() FROM \`$DB\`.\`$t\`)
             = (SELECT rows FROM ($LATEST) WHERE table_name = '$t')
           AND (SELECT count() FROM ($LATEST) WHERE table_name = '$t') = 1"
done

# Within each swapped build, every file was loaded whole: the records counted in the file without
# ClickHouse, the rows the insert wrote, and their sum against the swap's count.
assert_query "every file of every live build loaded exactly the records it holds" "
    SELECT countIf(f.source_rows != f.loaded_rows) = 0
    FROM \`$DB\`.uspto_patents_files AS f
    WHERE (f.table_name, f.build) IN (SELECT table_name, build FROM ($LATEST))"
assert_query "the files of each live build add up to the rows swapped in" "
    SELECT count() = 0 FROM (
        SELECT l.table_name, l.rows, l.files, sum(f.loaded_rows) AS s, count() AS n
        FROM ($LATEST) AS l
        INNER JOIN \`$DB\`.uspto_patents_files AS f ON f.table_name = l.table_name AND f.build = l.build
        GROUP BY l.table_name, l.rows, l.files
        HAVING s != l.rows OR n != l.files)"

# The yearly long-text tables: one file per year with no gap, from the first year of the series to
# the year before last (PatentsView runs two to three quarters behind, and a year's file appears with
# its fourth quarter), and per-year rows equal to the ledger's.
for t in g_claims g_brf_sum_text g_detail_desc_text g_draw_desc_text pg_claims pg_brf_sum_text pg_detail_desc_text pg_draw_desc_text; do
    first=1976; [[ "$t" == pg_* ]] && first=2001
    assert_query "uspto_patents_$t has every year from $first to the year before last" "
        SELECT min(file_year) = $first AND max(file_year) >= toYear(now()) - 2
           AND max(file_year) - min(file_year) + 1 = uniqExact(file_year)
        FROM \`$DB\`.uspto_patents_$t"
    assert_query "uspto_patents_$t per-year rows match the ledger" "
        SELECT count() = 0 FROM (
            SELECT file_year, count() AS n FROM \`$DB\`.uspto_patents_$t GROUP BY file_year) AS t
        FULL OUTER JOIN (
            SELECT file_year, loaded_rows FROM \`$DB\`.uspto_patents_files
            WHERE (table_name, build) IN (SELECT table_name, build FROM ($LATEST))
              AND table_name = 'uspto_patents_$t') AS l USING (file_year)
        WHERE t.n != l.loaded_rows"
done

# Anchors in the world. US utility patents are numbered consecutively from 3,930,271 on 1976-01-06,
# so the numbers present should nearly cover the range they span. Not entirely: numbers withdrawn
# before issue are only partly in the source - 99.40% coverage in the 2025-09-30 release, the holes
# spread evenly at 0.1-1% per million. A release that lost weekly files, or a parse that dropped
# rows, opens holes far larger than that.
assert_query "utility patent numbers cover their range" "
    SELECT count() / (max(n) - min(n) + 1) > 0.99 AND min(n) = 3930271
    FROM (SELECT toUInt64OrZero(patent_id) AS n FROM \`$DB\`.uspto_patents_g_patent
          WHERE patent_type = 'utility' AND match(patent_id, '^[0-9]+\$'))"
assert_min_rows uspto_patents_g_patent 9000000
assert_min_rows uspto_patents_pg_published_application 6500000
# A release covers grants to the end of a quarter and is published months later: the Q4 2025 release
# (data to 2025-12-31) came out in May 2026. 450 days allows for that and one missed release.
assert_query "grants start on 1976-01-06 and the newest is recent" "
    SELECT min(patent_date) = '1976-01-06' AND max(patent_date) >= today() - 450
    FROM \`$DB\`.uspto_patents_g_patent"
assert_query "every patent has a grant date" "
    SELECT countIf(patent_date IS NULL) = 0 FROM \`$DB\`.uspto_patents_g_patent"
assert_query "publications start in 2001" "
    SELECT toYear(min(published_date)) = 2001 FROM \`$DB\`.uspto_patents_pg_published_application"
# Impossible dates are NULL rather than saturated; they exist (1074-08-14) but must stay rare.
assert_query "impossible filing dates are rare" "
    SELECT countIf(filing_date IS NULL) / count() < 0.001 FROM \`$DB\`.uspto_patents_g_application"
assert_query "no date sits on the Date32 floor" "
    SELECT countIf(filing_date = toDate32('1900-01-01')) = 0 FROM \`$DB\`.uspto_patents_g_application"

# Coverage across tables. Nearly every granted patent has claims, an inventor and a CPC class; a
# table that loaded a fraction of its source would fall well short of these.
assert_query "almost every patent has claims" "
    SELECT (SELECT uniq(patent_id) FROM \`$DB\`.uspto_patents_g_claims)
         / (SELECT countIf(NOT ifNull(withdrawn, false)) FROM \`$DB\`.uspto_patents_g_patent) > 0.98"
assert_query "almost every patent has a disambiguated inventor" "
    SELECT (SELECT uniq(patent_id) FROM \`$DB\`.uspto_patents_g_inventor_disambiguated)
         / (SELECT count() FROM \`$DB\`.uspto_patents_g_patent) > 0.98"
assert_query "almost every patent has a detailed description" "
    SELECT (SELECT uniq(patent_id) FROM \`$DB\`.uspto_patents_g_detail_desc_text)
         / (SELECT countIf(NOT ifNull(withdrawn, false)) FROM \`$DB\`.uspto_patents_g_patent) > 0.97"
assert_query "almost every publication has claims" "
    SELECT (SELECT uniq(pgpub_id) FROM \`$DB\`.uspto_patents_pg_claims)
         / (SELECT count() FROM \`$DB\`.uspto_patents_pg_published_application) > 0.97"
assert_query "patents' claim counts agree with the claims table" "
    SELECT countIf(p.num_claims = c.n) / count() > 0.95
    FROM \`$DB\`.uspto_patents_g_patent AS p
    INNER JOIN (SELECT patent_id, count() AS n FROM \`$DB\`.uspto_patents_g_claims GROUP BY patent_id) AS c USING (patent_id)"
assert_query "citations point at patents that exist" "
    SELECT countIf(citation_patent_id IN (SELECT patent_id FROM \`$DB\`.uspto_patents_g_patent)) / count() > 0.95
    FROM \`$DB\`.uspto_patents_g_us_patent_citation
    WHERE match(citation_patent_id, '^[0-9]+\$') AND toUInt64OrZero(citation_patent_id) >= 3930271"
assert_unique uspto_patents_g_patent patent_id
assert_unique uspto_patents_pg_published_application pgpub_id

# The persistent-id tables are unpivoted from one column per PatentsView release; a header read
# wrong would collapse them to one release.
assert_query "the persistent inventor ids span many releases" "
    SELECT uniqExact(release_date) >= 10 FROM \`$DB\`.uspto_patents_g_persistent_inventor"

# The Patent Assignment Dataset.
assert_min_rows uspto_patents_assignment 5000000
assert_query "most assignment documents name a patent or application we know" "
    SELECT countIf(grant_doc_num IN (SELECT patent_id FROM \`$DB\`.uspto_patents_g_patent)) / countIf(grant_doc_num != '') > 0.9
    FROM \`$DB\`.uspto_patents_assignment_documentid"
assert_query "reel and frame compose the record id" "
    SELECT countIf(rf_id != reel_no * 10000 + frame_no) = 0 FROM \`$DB\`.uspto_patents_assignment"

monitor_finish

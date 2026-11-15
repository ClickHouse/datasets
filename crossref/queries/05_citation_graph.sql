-- The citation graph, from the reference lists themselves rather than Crossref's counters: which of
-- the loaded works are cited most often by the other loaded works. Coverage depends on how much of
-- the corpus is loaded, and on the publisher having deposited references at all.
--
-- Count first, then look up the thousand that survive. Joining `crossref_works` to all 2.2 billion
-- reference rows and aggregating `any(title)` out of the result carries a title and a journal name
-- through the aggregate state for every distinct DOI, and that state does not fit: the query asked
-- for 94 GB of temporary disk and died. Aggregating one string column first peaks at 29 GiB and
-- finishes in under seven minutes, and the join it ends with has a thousand rows on each side.
--
-- `crossref_works FINAL` because it is a ReplacingMergeTree keyed on the DOI; without it a work
-- whose rows have not merged yet would appear twice and take two of the thousand places.
SELECT
    t.doi AS doi,
    t.cited_by_loaded_works AS cited_by_loaded_works,
    w.title AS title,
    w.container_title AS venue
FROM (
    SELECT ref_doi AS doi, count() AS cited_by_loaded_works
    FROM crossref_references
    WHERE notEmpty(ref_doi)
    GROUP BY doi
    ORDER BY cited_by_loaded_works DESC
    LIMIT 1000
) AS t
LEFT JOIN crossref_works AS w FINAL ON w.doi = t.doi
ORDER BY cited_by_loaded_works DESC
-- Spill rather than fail on a machine smaller than the one this was measured on.
SETTINGS max_bytes_before_external_group_by = 4000000000;

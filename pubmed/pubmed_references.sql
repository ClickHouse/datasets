-- The citation graph, as the publishers deposited it with NCBI.
--
-- A modern PubMed record carries its reference list: 36.9 references on a sample of 3,000
-- citations from the 2026 baseline, and 92% of those name the PMID of the work they cite. That
-- makes this a usable graph between PubMed ids, not just a pile of citation strings - but only
-- where a publisher bothered. Coverage is a publisher-by-publisher matter and thins out going
-- backwards, so a reference count of zero means "not deposited" far more often than it means
-- "cites nothing".
--
-- `citation` is the reference as printed, which is what you have when `ref_pmid` is 0.
ATTACH TABLE datasets.pubmed_references UUID 'bac42eef-1dd6-5a7b-b84f-13338512f172'
(
    pmid UInt32 COMMENT 'The citing article',
    seq UInt16 COMMENT 'Position in the reference list, from 1',
    ref_pmid UInt32 COMMENT 'The cited article, or 0 where the publisher gave no PMID',
    citation String COMMENT 'The reference as free text'
)
ENGINE = ReplacingMergeTree
ORDER BY (pmid, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;

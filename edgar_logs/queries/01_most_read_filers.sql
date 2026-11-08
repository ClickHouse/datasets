-- Whose filings are read the most.
--
-- The log carries a Central Index Key and no name at all, so `edgar_filers` — the SEC's own
-- CIK-to-name list — is joined on to make the answer readable. It covers 87.0% of the CIKs
-- that appear in the log; a CIK with no match is one the SEC has since removed from the
-- lookup file, and the array comes back empty rather than the row disappearing.
--
-- `filed_as` is an array because a CIK keeps its number through every renaming and merger
-- and `edgar_filers` holds all of them with no date and no current-name flag. CIK 19617 is
-- CHEMICAL BANKING CORP, CHASE MANHATTAN CORP /DE/, J P MORGAN CHASE & CO and JPMORGAN
-- CHASE & CO — four decades of bank mergers in one cell, and worth keeping rather than
-- collapsing to an arbitrary one.
--
-- `uniq` rather than `uniqExact` throughout this dataset, for memory rather than for speed:
-- the exact form keeps a hash set per group and was holding 4.7 GiB a tenth of the way
-- through this query. HyperLogLog's ~1% error changes no answer worth having in a ranking.
--
-- It will not make this fast. The cost here is reading `ip` and `accession` across twelve
-- billion rows — the same query counting only `cik` runs at 33 million rows a second and
-- this one at 1.5 million. Expect minutes, and more while the dataset is still loading.
SELECT l.cik AS cik,
       groupUniqArray(f.name) AS filed_as,
       any(l.requests) AS requests,
       any(l.clients) AS clients,
       any(l.filings) AS filings
FROM (
    SELECT cik,
           count() AS requests,
           uniq(ip) AS clients,
           uniq(accession) AS filings
    FROM edgar_logs
    GROUP BY cik
    ORDER BY requests DESC
    LIMIT 1000
) AS l
LEFT JOIN edgar_filers AS f ON f.cik = l.cik
GROUP BY cik
ORDER BY requests DESC;

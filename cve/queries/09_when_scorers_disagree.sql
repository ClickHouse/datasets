-- Where the CNA and CISA's enrichment programme score the same CVE differently.
--
-- Both appear in cve_metrics, tagged by `container`. Comparing them only makes sense within one
-- CVSS version - v4.0 is not v3.1 recalibrated - so the join pins cvss_version as well.
--
-- A positive delta means the CNA rated its own product's vulnerability higher than CISA did; a
-- negative one means CISA rated it higher than the vendor. Neither is automatically the right
-- answer, but the shape of the distribution is informative about both.
SELECT
    round(c.base_score - a.base_score, 1) AS delta,
    count() AS cves,
    bar(count(), 0, max(count()) OVER (), 40) AS distribution
FROM cve_metrics AS c
INNER JOIN cve_metrics AS a USING (cve_id, cvss_version)
WHERE c.container = 'cna' AND a.container != 'cna'
  AND c.base_score > 0 AND a.base_score > 0
GROUP BY delta
ORDER BY delta;

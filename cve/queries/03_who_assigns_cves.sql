-- The CNAs: who hands out CVE identifiers, and what their records look like.
--
-- A CNA is an organisation authorised to assign CVE IDs in its own scope - a vendor for its own
-- products, a project for its own code, or MITRE as the assigner of last resort. The differences
-- below are differences in practice, not in severity: some CNAs score everything, some score
-- nothing and leave it to CISA's enrichment; some write a paragraph, some write a sentence.
SELECT
    assigner_short_name AS cna,
    count() AS cves,
    round(100 * countIf(cvss_score > 0) / count(), 1) AS pct_scored,
    round(100 * countIf(cvss_source != 'cna' AND cvss_score > 0) / nullIf(countIf(cvss_score > 0), 0), 1) AS pct_scored_by_someone_else,
    round(avg(cvss_score), 2) AS avg_score,
    round(100 * countIf(length(cwe_ids) > 0) / count(), 1) AS pct_with_cwe,
    round(avg(length(description))) AS avg_description_chars,
    min(toDate(date_published)) AS first_assignment
FROM cve
WHERE state = 'PUBLISHED'
GROUP BY cna
HAVING cves >= 500
ORDER BY cves DESC
LIMIT 1000;

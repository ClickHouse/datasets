-- The products the catalogue names most often.
--
-- One row per version claim, so a CVE that lists forty affected releases counts forty times
-- here; uniqExact(cve_id) is the honest "how many vulnerabilities" number and count() is "how
-- many claims".
--
-- The leaderboard is a measure of CNA diligence as much as of code quality. The Linux kernel
-- dominates because the kernel CNA assigns a CVE to essentially every fix it backports, and
-- WordPress plugins dominate the mid-table because Patchstack and Wordfence systematically
-- report them. Software nobody audits produces no CVEs at all.
--
-- The joins are written with ON rather than USING. Two USING clauses in a row over the same
-- column leave the second one unable to say which side it means, and the query does not run.
SELECT
    a.vendor AS vendor,
    a.product AS product,
    uniqExact(a.cve_id) AS cves,
    count() AS version_claims,
    round(avg(c.cvss_score), 2) AS avg_score,
    countIf(k.cve_id != '') AS known_exploited
FROM cve_affected AS a FINAL
INNER JOIN cve AS c ON c.cve_id = a.cve_id
LEFT JOIN cve_kev AS k ON k.cve_id = a.cve_id
WHERE c.state = 'PUBLISHED' AND a.vendor != ''
GROUP BY vendor, product
ORDER BY cves DESC
LIMIT 1000;

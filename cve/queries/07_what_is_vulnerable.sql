-- The products the catalogue names most often.
--
-- One row per version claim, so a CVE that lists forty affected releases counts forty times
-- here; uniqExact(cve_id) is the honest "how many vulnerabilities" number and count() is "how
-- many claims".
--
-- THE LEADERBOARD IS A MEASURE OF CNA DILIGENCE AS MUCH AS OF CODE QUALITY. The Linux kernel
-- dominates because the kernel CNA assigns a CVE to essentially every fix it backports, and
-- WordPress plugins dominate the mid-table because Patchstack and Wordfence systematically
-- report them. Software nobody audits produces no CVEs at all.
SELECT
    vendor,
    product,
    uniqExact(cve_id) AS cves,
    count() AS version_claims,
    round(avg(c.cvss_score), 2) AS avg_score,
    countIf(k.cve_id != '') AS known_exploited
FROM cve_affected AS a
INNER JOIN cve AS c USING (cve_id)
LEFT JOIN cve_kev AS k USING (cve_id)
WHERE c.state = 'PUBLISHED' AND vendor != ''
GROUP BY vendor, product
ORDER BY cves DESC
LIMIT 1000;

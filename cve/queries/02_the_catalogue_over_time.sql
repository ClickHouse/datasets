-- How many CVEs a year, and how severe.
--
-- The count is of the year the identifier was PUBLISHED, not the year in its name - a
-- CVE-2024- identifier published in 2026 is ordinary. Rejected records are excluded.
--
-- The growth is real and it is mostly CNA expansion: the CVE Program has delegated assignment
-- to hundreds of vendors and projects over the last decade, so more of what was always being
-- fixed now gets a number.
SELECT
    toYear(date_published) AS year,
    count() AS cves,
    countIf(cvss_severity = 'CRITICAL') AS critical,
    countIf(cvss_severity = 'HIGH') AS high,
    round(avg(cvss_score), 2) AS avg_score,
    uniqExact(assigner_short_name) AS assigning_cnas,
    bar(count(), 0, max(count()) OVER (), 40) AS growth
FROM cve
WHERE state = 'PUBLISHED' AND date_published > '1990-01-01'
GROUP BY year
ORDER BY year;

-- What each type of weakness pays, among the reports with a disclosed bounty.
SELECT
    weakness,
    count() AS reports,
    countIf(bounty > 0) AS paid,
    round(paid / reports, 3) AS paid_share,
    quantileExactIf(0.5)(bounty, bounty > 0) AS median_bounty,
    max(bounty) AS max_bounty
FROM hackerone_reports
WHERE weakness != ''
GROUP BY weakness
HAVING paid >= 10
ORDER BY median_bounty DESC, paid DESC;

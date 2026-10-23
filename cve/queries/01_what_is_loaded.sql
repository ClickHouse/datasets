-- The shape of the catalogue.
--
-- 18,630 of these records are REJECTED - withdrawn identifiers, kept forever so that references
-- to them still resolve. Almost every analysis wants `state = 'PUBLISHED'`, and a count that
-- forgets it runs about 4.5% high.
SELECT
    state,
    count() AS cves,
    min(toDate(date_published)) AS earliest_published,
    max(toDate(date_published)) AS latest_published,
    countIf(cvss_score > 0) AS with_a_score,
    countIf(length(cwe_ids) > 0) AS with_a_weakness,
    round(avg(affected_count), 1) AS avg_affected_entries,
    round(avg(reference_count), 1) AS avg_references,
    formatReadableSize(sum(length(record))) AS raw_json
FROM cve
GROUP BY state
ORDER BY cves DESC;

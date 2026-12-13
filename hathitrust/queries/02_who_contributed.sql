-- The libraries whose shelves the collection came from, and who scanned them.
--
-- content_provider_code is the institution that contributed the volume; the scanner is in
-- digitization_agent_code. Most of the collection is Google's work in a handful of large
-- research libraries.
SELECT
    content_provider_code AS library,
    count() AS volumes,
    uniqExact(ht_bib_key) AS records,
    round(100 * countIf(access = 'allow') / count(), 1) AS open_pct,
    round(100 * countIf(digitization_agent_code = 'google') / count(), 1) AS scanned_by_google_pct,
    topK(3)(lang) AS top_languages
FROM hathitrust_volumes
GROUP BY library
ORDER BY volumes DESC
LIMIT 1000;

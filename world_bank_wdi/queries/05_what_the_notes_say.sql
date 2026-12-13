-- The caveats, counted. Which indicators carry the most per-observation footnotes, and what
-- those footnotes most often say - "Estimate", "Provisional", "Data are classified as official
-- aid". A value with a note is not a worse value, but it is a different one.
SELECT n.note,
       count() AS times,
       uniqExact(n.indicator_code) AS indicators,
       uniqExact(n.country_code) AS countries
FROM world_bank_wdi_notes AS n
WHERE n.scope = 'observation'
GROUP BY n.note
ORDER BY times DESC
LIMIT 1000;

-- What the release covers: how much of each topic there is, and how far back it goes.
SELECT s.topic,
       uniqExact(w.indicator_code) AS indicators,
       count() AS observations,
       min(w.year) AS first_year,
       max(w.year) AS last_year
FROM world_bank_wdi AS w
INNER JOIN world_bank_wdi_series AS s USING (indicator_code)
GROUP BY s.topic
ORDER BY observations DESC;

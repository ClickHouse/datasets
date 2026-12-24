-- The published samples: who collected whom, and how many of them have a usable moment of birth.
--
-- The Gauquelins' own series are a1-a6, d6, d10, e1 and e3, and g55 is Michel Gauquelin's 1955
-- book. The skeptics' samples are cpara (Belgium, 1976), csicop (United States, 1979) and cfepp
-- (France, 1996). A person can be in several.
SELECT
    g.name AS sample,
    count() AS persons,
    countIf(p.birth_time_known) AS with_birth_time,
    countIf(p.birth_julian_day IS NOT NULL) AS with_universal_time,
    min(p.birth_date) AS first_birth,
    max(p.birth_date) AS last_birth
FROM gauquelin_persons AS p
ARRAY JOIN p.groups AS sample_slug
INNER JOIN gauquelin_groups AS g ON g.slug = sample_slug
GROUP BY sample
ORDER BY persons DESC;

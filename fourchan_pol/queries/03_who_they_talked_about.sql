-- The people /pol/ named, year by year.
--
-- spaCy's `PERSON` entities, counted per year, are a reasonable index of the board's
-- attention: politicians overwhelmingly, with the cast changing as each election and scandal
-- arrives and the previous one drops out entirely.
--
-- `mean_toxicity` is of the posts that mention them, which is not a statement about the
-- person - it is a statement about the register in which they were discussed. The spread
-- between the highest and lowest here is wider than the spread between months in query 02.
SELECT toYear(e.time) AS year,
       e.text AS person,
       count() AS mentions,
       round(avg(p.toxicity), 3) AS mean_toxicity
FROM fourchan_pol_entities AS e
INNER JOIN fourchan_pol_posts AS p ON e.no = p.no
WHERE e.label = 'PERSON' AND length(e.text) > 3
GROUP BY year, person
ORDER BY year, mentions DESC
LIMIT 1000;

-- Which countries' flags /pol/ posted under.
--
-- 4chan shows a flag on this board, derived from the poster's IP. The United States is about
-- half of everything, which is the first fact to know about a board whose politics are often
-- described as international.
--
-- `pct_over_0_8` varies by more between flags than it does between months, and some of that is
-- Perspective: the model scores non-native English and transliterated abuse differently from
-- the fluent kind. A flag ranking is a ranking of how the classifier reads a country's
-- posters, not of the posters.
SELECT country,
       any(country_name) AS name,
       count() AS posts,
       round(100 * count() / (SELECT countIf(country != '') FROM fourchan_pol_posts), 2) AS pct_of_board,
       round(avg(toxicity), 3) AS mean_toxicity,
       round(100 * countIf(toxicity > 0.8) / countIf(toxicity IS NOT NULL), 1) AS pct_over_0_8
FROM fourchan_pol_posts
WHERE country != '' AND country != 'XX'
GROUP BY country
HAVING posts > 100000
ORDER BY posts DESC
LIMIT 30;

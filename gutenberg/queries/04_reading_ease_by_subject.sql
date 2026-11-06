-- How hard the books are, by Library of Congress class. Flesch reading ease runs from about 0
-- (very difficult) to 100 (very easy); 60-70 is plain English. Children's literature and fiction
-- sit high, philosophy and law sit low.
SELECT
    lcc[1] AS lc_class,
    count() AS books,
    round(avg(reading_ease), 1) AS mean_reading_ease,
    round(quantile(0.5)(reading_ease), 1) AS median,
    bar(avg(reading_ease), 0, 100, 40) AS chart
FROM gutenberg_books FINAL
WHERE reading_ease IS NOT NULL AND length(lcc) > 0
GROUP BY lc_class
HAVING books > 200
ORDER BY mean_reading_ease DESC;

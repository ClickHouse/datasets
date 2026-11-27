-- A price index for generic drugs, from products priced both in 2014 and today. Each product's
-- yearly average is divided by its 2014 average, and the index is the median of those ratios.
--
-- Following the same products avoids the index moving just because new, dearer generics joined
-- the list.
WITH yearly AS (
    SELECT ndc, toYear(as_of_date) AS year, avg(toFloat64(nadac_per_unit)) AS p
    FROM nadac
    WHERE classification_for_rate_setting = 'G'
    GROUP BY ndc, year
),
panel AS (
    SELECT ndc FROM yearly
    GROUP BY ndc
    HAVING min(year) <= 2014 AND max(year) >= toYear(today()) - 1
)
SELECT
    year,
    count() AS products,
    round(quantileExact(0.5)(p / base), 3) AS median_vs_2014
FROM yearly
INNER JOIN (SELECT ndc, p AS base FROM yearly WHERE year = 2014) AS b USING (ndc)
WHERE ndc IN (SELECT ndc FROM panel)
GROUP BY year
ORDER BY year;

-- How far back each survey actually goes, and what the oldest numbers in the dataset are.
--
-- The CPI starts in 1913 and is the reason `date` is a Date32: Date begins in 1970 and would
-- have clamped half a century of it onto one day. The second half of this is that first decade
-- itself - the index at 9.8 in 1913 against 320-odd today, which is the whole twentieth century
-- in one column.
SELECT
    o.survey,
    any(s.title) AS survey_name,
    min(o.year) AS first_year,
    countIf(o.year < 1950) AS rows_before_1950
FROM bls_observations AS o
INNER JOIN bls_surveys AS s ON s.survey = o.survey
GROUP BY o.survey
HAVING first_year < 1970
ORDER BY first_year;

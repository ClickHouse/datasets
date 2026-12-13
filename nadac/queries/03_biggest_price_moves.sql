-- The drugs whose acquisition price moved most in the last year. Each product's price in the
-- newest weekly list is compared with its price in the list fifty-two weeks earlier.
--
-- NADAC prices a drug, not a package, so every NDC of one drug carries the same price and the
-- products are grouped by description. Most of the list is generics, whose price depends on how
-- many manufacturers still make them - one leaving the market can multiply it.
WITH
    (SELECT max(as_of_date) FROM nadac) AS latest,
    (SELECT max(as_of_date) FROM nadac WHERE as_of_date <= latest - 364) AS year_ago
SELECT
    ndc_description AS drug,
    any(classification_for_rate_setting) AS class,
    any(pricing_unit) AS unit,
    round(avgIf(nadac_per_unit, as_of_date = year_ago), 4) AS then,
    round(avgIf(nadac_per_unit, as_of_date = latest), 4) AS now,
    round(now / then, 1) AS ratio
FROM nadac
WHERE as_of_date IN (latest, year_ago)
GROUP BY ndc_description
HAVING countIf(as_of_date = latest) > 0 AND countIf(as_of_date = year_ago) > 0
ORDER BY ratio DESC
LIMIT 1000;

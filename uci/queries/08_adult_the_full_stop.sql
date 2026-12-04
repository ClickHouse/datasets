-- Adult's test labels end in a full stop, and its training labels do not.
--
-- '<=50K' in adult.data, '<=50K.' in adult.test. Compare the raw labels and the two files share
-- no class at all, which is how a model scored on the test file comes to get every row wrong.
-- `income` is the label without the stop, so the two agree; `income_raw` is what the files say.
-- The share above $50,000 is the same in both, about 24%, which is the sign the split is fair.
SELECT file, income_raw, income, count() AS people,
       round(count() / sum(count()) OVER (PARTITION BY file), 3) AS share
FROM uci_adult
GROUP BY file, income_raw, income
ORDER BY file, income;

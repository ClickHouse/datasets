-- The classes are far from balanced, and the reason is house numbers.
--
-- A one is the commonest digit by a wide margin - nearly a fifth of the training set - and the
-- counts then fall away roughly as the leading-digit law predicts, because a house number of
-- two or three digits starts with a small one far more often than a large one. A classifier
-- that always answered 1 would be right 18.9% of the time on train and 19.6% on test, not 10%.
SELECT label,
       countIf(split = 'train') AS train,
       countIf(split = 'test') AS test,
       countIf(split = 'extra') AS extra,
       round(100 * train / sum(train) OVER (), 1) AS train_pct
FROM svhn
GROUP BY label
ORDER BY label;

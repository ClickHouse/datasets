-- The datasets that publish several frequencies in one table, which is the trap here.
--
-- AVIA_PAOC carries annual, quarterly and monthly columns side by side, so 1993, 1993-Q1 and
-- 1993-01 are three different observations that all begin on 1 January 1993. A query that groups
-- by `date` without filtering `period_type` counts the year, its quarters and its months and
-- then adds them together - about three times the right answer, and nothing about the result
-- looks wrong.
--
-- This finds every dataset it can happen to.
SELECT
    o.dataset,
    any(d.title) AS title,
    groupUniqArray(o.period_type) AS period_types,
    formatReadableQuantity(count()) AS observations
FROM eurostat_observations AS o
INNER JOIN eurostat_datasets AS d ON d.code = o.dataset
GROUP BY o.dataset
HAVING length(period_types) > 1
ORDER BY count() DESC
LIMIT 1000;

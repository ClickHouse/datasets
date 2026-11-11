-- Table 1.1.5 as BEA prints it: gross domestic product and the four things it is made of.
--
-- This is the point of keeping `bea_table_lines`. A published NIPA table is a list of series in
-- a particular order with a particular indentation, and reproducing it is a join rather than a
-- piece of application code that has to know the series codes.
--
-- `default_scale` of -6 means BEA prints these in millions; the division makes it billions.
--
-- The share is computed against a scalar subquery for line 1 rather than against a window
-- function over the result: `any(value) OVER ()` picks whichever row the engine reaches first,
-- which is not GDP, and produces a column of percentages that add up to five hundred.
SELECT
    l.line_no,
    s.label,
    s.metric,
    round(o.value / 1000, 1) AS billions_2024,
    round(o.value / (SELECT value FROM bea_observations
                     WHERE series = 'A191RC' AND freq = 'A' AND period = '2024') * 100, 1) AS pct_of_gdp
FROM bea_table_lines AS l
INNER JOIN bea_series AS s ON s.series = l.series
INNER JOIN bea_observations AS o ON o.series = l.series AND o.freq = 'A' AND o.period = '2024'
WHERE l.table_id = 'T10105'
ORDER BY l.line_no
LIMIT 15;

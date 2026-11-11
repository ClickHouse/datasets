-- The NIPA tables, by the numbers everyone cites them by, and how big each one is.
--
-- "Table 1.1.5" is nominal GDP by expenditure component and "Table 2.1" is personal income;
-- those names are how the whole literature refers to this data. The table id is BEA's own
-- compressed form - T10105 for 1.1.5 - and `bea_table_lines` is what maps each printed line to
-- the series on it.
--
-- Not every table id is a number. Beside the 1.x to 7.x NIPA tables there are the government
-- finance summaries, the OECD-format presentations and a handful of reference tables, which is
-- why this orders by size rather than by name.
SELECT
    t.table_id,
    t.table_title,
    count(DISTINCT l.series) AS series,
    max(l.line_no) AS lines
FROM bea_tables AS t
INNER JOIN bea_table_lines AS l ON l.table_id = t.table_id
GROUP BY t.table_id, t.table_title
ORDER BY series DESC
LIMIT 40;

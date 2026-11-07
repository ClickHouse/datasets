-- A bill that passes is not always the bill that was introduced.
--
-- H.R. 133 of the 116th Congress was introduced on 3 January 2019 as five and a half
-- kilobytes of text, "To promote economic partnership and cooperation between the United
-- States and Mexico". It was enrolled on 21 December 2020 at 5.96 MB, as the Consolidated
-- Appropriations Act, 2021 — the omnibus that carried the second round of coronavirus
-- relief. The bill number is the same. Nothing else is.
--
-- This is the legislative vehicle: a small measure that has already passed one chamber is
-- a procedural shortcut, so when a deal is struck late in a session the text of the deal is
-- substituted into whatever vehicle is to hand. `govinfo_bill_text` is one row a version, so
-- the practice is simply visible — introduced beside enrolled, in the same row.
SELECT concat(upper(bill_type), ' ', toString(number)) AS measure,
       congress,
       round(maxIf(length(text), version IN ('ih', 'is')) / 1024) AS introduced_kb,
       round(maxIf(length(text), version = 'enr') / 1024) AS enrolled_kb,
       maxIf(official_title, version IN ('ih', 'is')) AS introduced_as,
       maxIf(official_title, version = 'enr') AS enacted_as
FROM govinfo_bill_text
GROUP BY congress, bill_type, number
HAVING introduced_kb > 0 AND enrolled_kb > 0
ORDER BY enrolled_kb - introduced_kb DESC
LIMIT 20;

-- Mossack Fonseca's business year by year: companies incorporated in the Panama Papers, and how
-- many of them have since been struck off the register.
--
-- It doubled every few years through the 1990s, peaked at 13,246 new companies in 2005, and fell
-- by a third by 2015, the last full year before the leak. Nine in ten of the companies
-- incorporated before 2000 have been struck off - an offshore company is usually not wound up,
-- it simply stops paying its registry fees.
SELECT
    toYear(incorporation_date) AS year,
    count() AS incorporated,
    countIf(struck_off_date IS NOT NULL) AS since_struck_off,
    bar(incorporated, 0, 14000, 40) AS chart
FROM icij_offshore_leaks_nodes
WHERE node_type = 'entity' AND leak = 'Panama Papers' AND year BETWEEN 1975 AND 2015
GROUP BY year
ORDER BY year;

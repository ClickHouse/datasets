-- How much of XBRL is private vocabulary.
--
-- A custom tag is one the filer invented, so it is not comparable with anything else. They are
-- the large majority of distinct elements and a small minority of facts, which is the shape you
-- want - but the long tail is why cross-company analysis has to work from standard tags.
SELECT t.custom,
       uniqExact(n.tag) AS distinct_tags,
       count() AS facts,
       round(100.0 * count() / sum(count()) OVER (), 1) AS pct_of_facts
FROM sec_financials AS n
INNER JOIN sec_financials_tags AS t ON t.tag = n.tag AND t.version = n.version
WHERE n.ddate >= toDate('2023-01-01')
GROUP BY t.custom;

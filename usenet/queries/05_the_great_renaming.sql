-- The Great Renaming, visible in the data.
--
-- In 1986-87 Usenet reorganised its entire namespace: the flat `net.*` hierarchy was replaced
-- by the "Big Seven" (comp, misc, news, rec, sci, soc, talk). It was contentious, it took
-- months, and it is one of the few moments in the net's history with a sharp before and after.
-- Here it is as a table: net.* collapses from 232,156 articles to nothing in three years while
-- comp.* goes from zero to the largest hierarchy on the net.
SELECT toYear(date) AS year,
       countIf(startsWith(newsgroup, 'net.')) AS net_star,
       countIf(startsWith(newsgroup, 'comp.')) AS comp_star,
       countIf(startsWith(newsgroup, 'rec.')) AS rec_star,
       countIf(startsWith(newsgroup, 'talk.')) AS talk_star,
       countIf(startsWith(newsgroup, 'soc.')) AS soc_star
FROM usenet_articles
WHERE date BETWEEN '1983-01-01' AND '1991-07-01'
GROUP BY year
ORDER BY year;

-- Full-text search with no index: how a phrase entered the law and stayed.
--
-- There is no text index on this table, so the only thing the engine can do is read the
-- column. That costs what it costs: 34 GiB of ZSTD(9) is about three minutes to decompress
-- for the whole corpus, so this example is scoped to the court the doctrine belongs to -
-- 521,837 Supreme Court opinions, around fifty seconds. Drop the `WHERE o.cluster_id IN`
-- clause to search all 10,903,928, and wait.
--
-- The phrase is Holmes's, from Schenck in 1919, and the decades trace its career: one use in
-- the 1910s, a peak through the loyalty and subversion cases of the 1940s to the 1960s, then
-- a fall after Brandenburg replaced the test in 1969. By the 2000s it is down to single
-- figures. A doctrine's whole life, counted.
SELECT intDiv(toYear(c.date_filed), 10) * 10 AS decade,
       count() AS opinions_using_the_phrase
FROM courtlistener_opinions AS o
INNER JOIN courtlistener_clusters AS c ON c.id = o.cluster_id
WHERE o.cluster_id IN (
          SELECT cl.id FROM courtlistener_clusters AS cl
          INNER JOIN courtlistener_dockets AS d ON d.id = cl.docket_id
          WHERE d.court_id = 'scotus')
  AND positionCaseInsensitive(o.text, 'clear and present danger') > 0
  AND c.date_filed BETWEEN '1900-01-01' AND today()
GROUP BY decade
ORDER BY decade;

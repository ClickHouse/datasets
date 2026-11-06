-- Ten million opinions, searched for a phrase, in one scan.
--
-- There is no full-text index on the column; this is a straight scan of every opinion, and
-- it finishes because scanning a compressed column is what the engine is for. The phrase is
-- the one Holmes used in 1919 and the Court spent the next fifty years narrowing; the dates
-- show it entering the language and staying there long after the test was replaced.
SELECT toStartOfInterval(c.date_filed, INTERVAL 10 YEAR) AS decade,
       count() AS opinions_using_the_phrase
FROM courtlistener_opinions AS o
INNER JOIN courtlistener_clusters AS c ON c.id = o.cluster_id
WHERE positionCaseInsensitive(o.text, 'clear and present danger') > 0
  AND c.date_filed BETWEEN '1900-01-01' AND today()
GROUP BY decade
ORDER BY decade;

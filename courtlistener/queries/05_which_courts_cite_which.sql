-- Precedent flows downhill, and this is the shape of it.
--
-- All 78 million edges of the citation graph, resolved to the court at each end.
--
-- The top of the list is the hierarchy doing what it is supposed to: every federal circuit
-- cites the Supreme Court, and every state's intermediate appellate court cites its own
-- supreme court. What is less obvious is sideways traffic. State supreme courts cite *other
-- states'* supreme courts 2,207,912 times, against 1,512,322 citations to the Supreme Court
-- of the United States - half as many again. A question of first impression in one state has
-- usually been answered in another, and there is no appeal to Washington on a question of
-- state law.
WITH edges AS (
    SELECT cm.citing_opinion_id AS citing, cm.cited_opinion_id AS cited
    FROM courtlistener_citation_map AS cm
),
opinion_court AS (
    SELECT o.id AS opinion_id, d.court_id AS court_id
    FROM courtlistener_opinions AS o
    INNER JOIN courtlistener_clusters AS c ON c.id = o.cluster_id
    INNER JOIN courtlistener_dockets AS d ON d.id = c.docket_id
)
SELECT a.court_id AS citing_court,
       b.court_id AS cited_court,
       count() AS citations
FROM edges
INNER JOIN opinion_court AS a ON a.opinion_id = edges.citing
INNER JOIN opinion_court AS b ON b.opinion_id = edges.cited
WHERE a.court_id != b.court_id
GROUP BY citing_court, cited_court
ORDER BY citations DESC
LIMIT 1000;

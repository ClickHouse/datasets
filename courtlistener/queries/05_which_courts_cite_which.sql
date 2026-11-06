-- Precedent flows downhill, and this is the shape of it.
--
-- Every edge of the citation graph resolved to the court at each end. A federal court of
-- appeals cites the Supreme Court constantly and the Supreme Court cites it rarely; state
-- supreme courts cite each other across state lines more than you might expect, because a
-- question of first impression in one state has usually been answered in another.
WITH edges AS (
    SELECT cm.citing_opinion_id AS citing, cm.cited_opinion_id AS cited
    FROM courtlistener_citation_map AS cm
    LIMIT 20000000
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
LIMIT 25;

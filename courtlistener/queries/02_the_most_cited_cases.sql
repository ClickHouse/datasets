-- The cases American courts lean on most, counted from the citation graph rather than taken
-- from anybody's list.
--
-- The result is a civil procedure syllabus. Summary judgment, pleading standards and the
-- standard of review are cited tens of thousands of times each, because every court that
-- disposes of a case has to say which test it applied. The famous constitutional decisions
-- are further down: they settle a question once, and a question that is settled stops being
-- argued.
SELECT c.case_name AS case_name,
       ct.citation_string AS court,
       toYear(c.date_filed) AS year,
       m.times_cited AS times_cited
FROM (
    SELECT o.cluster_id AS cluster_id, count() AS times_cited
    FROM courtlistener_citation_map AS cm
    INNER JOIN courtlistener_opinions AS o ON o.id = cm.cited_opinion_id
    GROUP BY cluster_id
    ORDER BY times_cited DESC
    LIMIT 1000
) AS m
INNER JOIN courtlistener_clusters AS c ON c.id = m.cluster_id
LEFT JOIN courtlistener_dockets AS d ON d.id = c.docket_id
LEFT JOIN courtlistener_courts AS ct ON ct.id = d.court_id
ORDER BY times_cited DESC;

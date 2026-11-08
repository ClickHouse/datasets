-- The six tables, and how far back each of them reaches.
--
-- The opinion count is larger than the case count because a case decided with a dissent and
-- two concurrences produces four opinion documents. The docket count is larger again, because
-- a court opens a file whether or not anybody ends up writing an opinion.
--
-- The UNION is wrapped so that ORDER BY has something to refer to: an alias from the first
-- branch is not in scope outside it, and `ORDER BY rows DESC` on the union itself fails with
-- `Unknown expression identifier`.
SELECT * FROM (
    SELECT 'opinions' AS table, count() AS rows, '' AS first, '' AS last
    FROM courtlistener_opinions
    UNION ALL
    SELECT 'cases (clusters)', count(), toString(min(date_filed)), toString(max(date_filed))
    FROM courtlistener_clusters WHERE date_filed BETWEEN '1600-01-01' AND today()
    UNION ALL
    SELECT 'dockets', count(), toString(min(date_filed)), toString(max(date_filed))
    FROM courtlistener_dockets WHERE date_filed BETWEEN '1600-01-01' AND today()
    UNION ALL
    SELECT 'citations between opinions', count(), '', '' FROM courtlistener_citation_map
    UNION ALL
    SELECT 'reporter citations', count(), '', '' FROM courtlistener_citations
    UNION ALL
    SELECT 'courts', count(), toString(min(start_date)), '' FROM courtlistener_courts
)
ORDER BY rows DESC;

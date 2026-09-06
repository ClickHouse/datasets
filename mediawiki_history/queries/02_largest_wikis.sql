-- The twenty wikis with the most revisions, with their editors and the span of their history.
SELECT
    wiki_db,
    count() AS revisions,
    uniqExact(event_user_text) AS editors,
    uniqExact(page_id) AS pages,
    toDate(min(event_timestamp)) AS first_edit,
    toDate(max(event_timestamp)) AS last_edit
FROM mediawiki_history
WHERE event_entity = 'revision' AND event_type = 'create'
GROUP BY wiki_db
ORDER BY revisions DESC
LIMIT 20;

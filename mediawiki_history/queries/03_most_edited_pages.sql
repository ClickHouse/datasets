-- The most edited articles of the English Wikipedia. Namespace 0 is the article namespace, and
-- page_title is the current title, so a page that was moved is counted under its present name.
SELECT
    page_title,
    count() AS revisions,
    uniqExact(event_user_text) AS editors,
    countIf(revision_is_identity_reverted) AS reverted
FROM mediawiki_history
WHERE wiki_db = 'enwiki' AND event_entity = 'revision' AND event_type = 'create' AND page_namespace = 0
GROUP BY page_title
ORDER BY revisions DESC
LIMIT 1000;

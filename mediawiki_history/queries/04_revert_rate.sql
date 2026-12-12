-- What share of edits gets reverted, by year and by kind of editor. revision_is_identity_reverted is
-- precomputed by the dump: the revision was undone by a later one that restored an earlier state.
SELECT
    toYear(event_timestamp) AS year,
    multiIf(event_user_is_anonymous, 'anonymous', notEmpty(event_user_is_bot_by), 'bot', 'registered') AS editor,
    count() AS revisions,
    round(100 * countIf(revision_is_identity_reverted) / count(), 2) AS reverted_percent
FROM mediawiki_history
WHERE wiki_db = 'enwiki' AND event_entity = 'revision' AND event_type = 'create'
  AND year BETWEEN 2005 AND toYear(now()) - 1
GROUP BY year, editor
ORDER BY year, editor
FORMAT Chart
SETTINGS chart_y = 'reverted_percent', chart_series = 'editor';

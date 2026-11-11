-- The MediaWiki `page` table: every page on Commons, of every kind.
SELECT page_id,
       page_namespace AS namespace,
       page_title AS title,
       page_is_redirect != 0 AS is_redirect,
       page_len AS length,
       parseDateTimeBestEffortOrZero(page_touched) AS touched,
       ifNull(page_content_model, '') AS content_model
FROM file('__FILE__', MySQLDump)

-- What the world posted in. The charset is declared in the article's own Content-Type, and
-- the national hierarchies are most of this archive - `de`, `it`, `italia`, `japan`, `dk`,
-- `telepac` - so the encodings are a rough map of where the traffic came from.
SELECT upper(extract(content_type, 'charset=["'']?([A-Za-z0-9_-]+)')) AS charset,
       count() AS articles,
       uniqExact(spool_group) AS groups
FROM usenet_text_articles
WHERE charset != ''
GROUP BY charset
ORDER BY articles DESC
LIMIT 25;

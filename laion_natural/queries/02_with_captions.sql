-- The most natural-looking photographs on Flickr with their captions, joined to Re-LAION-5B along the shared (domain, url) sort key.
SELECT n.url, n.natural_score, r.caption, r.original_width, r.original_height
FROM laion_natural AS n
INNER JOIN relaion_5b AS r ON r.domain = n.domain AND r.url = n.url
WHERE n.domain = 'live.staticflickr.com' AND r.domain = 'live.staticflickr.com' AND r.subset = 'en'
ORDER BY n.natural_score DESC
LIMIT 1000;

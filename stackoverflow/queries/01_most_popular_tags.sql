-- Most popular tags on Stack Overflow.
SELECT arrayJoin(arrayFilter(t -> t != '', splitByChar('|', Tags))) AS tag, count() AS c FROM stackoverflow_posts GROUP BY tag ORDER BY c DESC LIMIT 1000;

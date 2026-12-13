-- The same event through different newsrooms: which outlets covered it, how fast, and in what
-- tone. This is what the mentions table is for - gdelt_events can only tell you how many.
SELECT m.mention_source_name AS outlet,
       count() AS mentions,
       round(avg(dateDiff('minute', m.event_time_date, m.mention_time_date))) AS avg_minutes_behind,
       round(avg(m.mention_doc_tone), 2) AS avg_tone
FROM gdelt_mentions AS m
WHERE m.event_time_date >= now() - INTERVAL 30 DAY AND m.mention_doc_tone IS NOT NULL
GROUP BY outlet HAVING mentions > 1000
ORDER BY mentions DESC LIMIT 1000;

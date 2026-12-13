-- The single most-reported events in the archive. num_articles counts distinct articles, which is
-- the closest thing GDELT has to "how big was this".
SELECT day, event_code, actor1_name, actor2_name, action_geo_fullname,
       num_articles, round(goldstein_scale, 1) AS goldstein, round(avg_tone, 1) AS tone, source_url
FROM gdelt_events
WHERE num_articles > 0
ORDER BY num_articles DESC LIMIT 1000;

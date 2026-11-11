-- /pol/ by hour of the day, in UTC, and whether the hour changes the register.
--
-- The volume curve is the US waking up: the trough is around 10:00 UTC, which is the small
-- hours in North America, and the peak is the American evening. For a board that shows a flag
-- on every post and is half American, that is the shape to expect.
--
-- The toxicity curve is the interesting one, because it is not flat and it does not track the
-- volume. The quietest hours are the worst ones.
SELECT toHour(time) AS hour_utc,
       count() AS posts,
       bar(count(), 0, (SELECT max(c) FROM (SELECT count() AS c FROM fourchan_pol_posts GROUP BY toHour(time))), 40) AS volume,
       round(avg(toxicity), 4) AS mean_toxicity,
       round(100 * countIf(toxicity > 0.8) / countIf(toxicity IS NOT NULL), 2) AS pct_over_0_8
FROM fourchan_pol_posts
GROUP BY hour_utc
ORDER BY hour_utc;

-- Are songs getting shorter? The median length of what each pop station played, by year.
-- Classical and kids' stations are left out: a movement and a nursery rhyme are not songs.
SELECT toYear(played_time) AS year,
       round(medianIf(duration, station = 'triplej')) AS triplej_s,
       round(medianIf(duration, station = 'doublej')) AS doublej_s,
       round(medianIf(duration, station = 'unearthed')) AS unearthed_s,
       round(medianIf(duration, station = 'country')) AS country_s,
       round(medianIf(duration, station = 'jazz')) AS jazz_s
FROM abc_radio_plays FINAL
WHERE duration BETWEEN 30 AND 3600
GROUP BY year
ORDER BY year

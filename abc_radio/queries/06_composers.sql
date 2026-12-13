-- The composers ABC Classic and Classic 2 lean on, and how many hours of each they broadcast.
SELECT composer, count() AS plays, round(sum(duration) / 3600) AS hours,
       round(100 * countIf(station = 'classic2') / count()) AS pct_on_classic2
FROM abc_radio_plays FINAL
ARRAY JOIN artist_names AS composer, artist_types AS type
WHERE station IN ('classic', 'classic2') AND type = 'primaryComposer' AND composer != ''
GROUP BY composer
ORDER BY hours DESC
LIMIT 1000

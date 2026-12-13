-- Unearthed is triple j's station for unsigned Australian artists. Which artists made the jump to
-- the main station, and how long after their first Unearthed play did it take?
SELECT artist_id, any(name) AS artist,
       minIf(played_time, station = 'unearthed') AS first_unearthed,
       minIf(played_time, station = 'triplej') AS first_triplej,
       dateDiff('day', first_unearthed, first_triplej) AS days_later,
       countIf(station = 'triplej') AS triplej_plays
FROM abc_radio_plays FINAL
ARRAY JOIN artist_ids AS artist_id, artist_names AS name, artist_types AS type
WHERE station IN ('unearthed', 'triplej') AND type = 'primary'
GROUP BY artist_id
HAVING first_unearthed > '2014-06-01' AND first_triplej > first_unearthed
ORDER BY triplej_plays DESC
LIMIT 1000

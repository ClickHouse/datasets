-- How Australian each station is, by ABC's own flag on the primary artists of what it played.
-- The flag is NULL for about half of all credits, so the share is of the plays where ABC has said.
SELECT station, year,
       round(100 * countIf(aus) / countIf(aus IS NOT NULL), 1) AS pct_australian,
       round(100 * countIf(aus IS NULL) / count(), 1) AS pct_unflagged,
       count() AS plays
FROM
(
    SELECT station, toYear(played_time) AS year,
           -- the play counts as Australian when any primary artist is
           arrayMax(arrayMap((f, t) -> if(t = 'primary', toInt8(ifNull(f, -1)), -2),
                             artist_is_australian, artist_types)) AS m,
           multiIf(m = 1, true, m = 0, false, NULL) AS aus
    FROM abc_radio_plays FINAL
    WHERE notEmpty(artist_ids)
)
GROUP BY station, year
ORDER BY station, year
FORMAT Chart
SETTINGS chart_x = 'year', chart_y = 'pct_australian', chart_series = 'station';

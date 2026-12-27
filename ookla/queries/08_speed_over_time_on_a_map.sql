-- The world's download speed since 2019, as an animated map: slow is red, and fast is green.
--
--     clickhouse client --database datasets --queries-file 08_speed_over_time_on_a_map.sql > speed.png
--
-- The first frame is the year 2019, and each next frame is one quarter later. A frame is the mean of twelve
-- months, weighted by tests: a single quarter has no tests in many of the pixels, and the map would flicker.
--
-- The colour is on a logarithmic scale: 5 Mbit/s is dark red, 50 is orange, and 500 is green.
--
-- Russia goes dark at the end, because it blocked Speedtest in July 2025. To see the cellular networks, change
-- 'fixed' to 'mobile': there India goes from dark orange to yellow in one year, starting at the end of 2022.
SELECT
    toUInt32(dateDiff('quarter', toDate('2019-10-01'), year_end) * 24) AS t,  -- in units of 1/60 of a second
    x, y,
    least(0.65 + 0.7 * speed, 2.3 - 2 * speed) AS r,
    0.1 + 1.1 * speed AS g,
    0.15 + 0.3 * speed * speed AS b
FROM
(
    SELECT
        addQuarters(quarter_start, later) AS year_end,
        toInt32((tile_x + 180) / 360 * 1440) AS x,
        toInt32((0.335 - asinh(tan(radians(tile_y))) / pi() / 2) * 1440) AS y,  -- Mercator, from 76 degrees north
        greatest(0, least(1, log10(sum(avg_d_kbps * tests) / sum(tests) / 5000) / 2)) AS speed
    FROM ookla_performance
    ARRAY JOIN range(4) AS later
    WHERE type = 'fixed'
      AND year_end BETWEEN '2019-10-01' AND (SELECT max(quarter_start) FROM ookla_performance)
    GROUP BY year_end, x, y
)
SETTINGS output_format_image_width = 1440, output_format_image_height = 760
FORMAT PNG;

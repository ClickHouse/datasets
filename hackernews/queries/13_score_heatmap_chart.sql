-- How fast the stories on the front page collect points: a row per story, a column per hour of the last two days.
-- The colour is the square root of the points gained in the hour, so that slow stories stay visible next to the hits.
-- The same data as in 12_score_heatmap.sql, drawn by FORMAT Chart instead of pixel by pixel.
WITH
    (SELECT max(update_time) FROM hackernews_top WHERE type = 'top') AS latest,
    (SELECT argMax(ids, update_time) FROM hackernews_top WHERE type = 'top' AND update_time >= latest) AS front_page,
    toStartOfHour(latest) - INTERVAL 47 HOUR AS since
SELECT since + INTERVAL n HOUR AS hour,
       leftPad(toString(points), 4) || '  ' || substringUTF8(title, 1, 60) AS story,
       round(sqrt(greatest(gain, 0)), 2) AS sqrt_points_gained
FROM
(
    SELECT id, argMax(score, update_time) AS points, argMax(title, update_time) AS title,
           maxIf(score, update_time < since) AS before,
           maxResample(0, 48, 1)(score, if(update_time < since, -1, dateDiff('hour', since, update_time))) AS observed,
           arrayPopFront(arrayDifference(arrayFill(s -> s != 0, arrayPushFront(observed, before)))) AS gains
    FROM hackernews_changes
    WHERE id IN (SELECT arrayJoin(front_page))
    GROUP BY id
    ORDER BY points DESC, id LIMIT 60
)
ARRAY JOIN gains AS gain, range(48) AS n
ORDER BY points DESC, id, hour
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_x = 'hour', chart_y = 'story', chart_value = 'sqrt_points_gained', chart_image_width = 1200;

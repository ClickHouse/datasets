-- The top 100 topics of English Wikipedia over the last 12 full months, as a heatmap. A row per page, the most viewed on top, and a column per day.
-- The colour is the views in the day as a percentage of the best day of the same page: a spike is a dark line, a steady page is an even band.
--
-- The main page, the service pages and the requests without a title are not topics, so they are left out.
-- The top is chosen from the by_month projection, under a billion rows instead of about 100 billion; the days are then a primary key lookup on 100 paths.
-- The months are in subqueries so that the projection is used: a bare today() in the condition prevents it.
WITH top AS
(
    SELECT path
    FROM wikistat
    WHERE project = 'en' AND subproject IN ('', 'm')
        AND toStartOfMonth(time) >= (SELECT toStartOfMonth(today()) - INTERVAL 12 MONTH) AND toStartOfMonth(time) < (SELECT toStartOfMonth(today()))
        AND path NOT IN ('Main_Page', '-', '.xxx')
        AND NOT match(path, '^(Special|Wikipedia|Wiktionary|Portal|File|Help|Category|Template|User|Talk|User_talk|Wikipedia_talk):')
    GROUP BY path
    ORDER BY sum(hits) DESC
    LIMIT 100
)
SELECT day, substringUTF8(replaceAll(path, '_', ' '), 1, 50) AS topic, round(100 * views / peak, 4) AS percent_of_peak
FROM
(
    SELECT path, toDate(time) AS day, sum(hits) AS views, sum(views) OVER (PARTITION BY path) AS total, max(views) OVER (PARTITION BY path) AS peak
    FROM wikistat
    WHERE project = 'en' AND subproject IN ('', 'm') AND time >= toStartOfMonth(today()) - INTERVAL 12 MONTH AND time < toStartOfMonth(today()) AND path IN (SELECT path FROM top)
    GROUP BY path, day
)
ORDER BY total DESC, path, day
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_x = 'day', chart_y = 'topic', chart_value = 'percent_of_peak', chart_grid_size = 366, chart_image_width = 1600;

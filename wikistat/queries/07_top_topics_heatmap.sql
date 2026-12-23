-- The top 100 topics of English Wikipedia over the last 365 days, as a heatmap. A row per page, the most viewed on top, and a column per day.
-- The colour is the views in the day as a percentage of the best day of the same page: a spike is a dark line, a steady page is an even band.
--
-- The top is chosen by the hours with at least 100 views: this keeps the long tail of pages out of memory.
-- The main page, the service pages and the requests without a title are not topics, so they are left out.
-- Choosing the top reads a year of every page, about 100 billion rows; the days are then a primary key lookup on 100 paths.
WITH top AS
(
    SELECT path
    FROM wikistat
    WHERE project = 'en' AND subproject IN ('', 'm') AND time >= today() - 365 AND time < today() AND hits >= 100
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
    WHERE project = 'en' AND subproject IN ('', 'm') AND time >= today() - 365 AND time < today() AND path IN (SELECT path FROM top)
    GROUP BY path, day
)
ORDER BY total DESC, path, day
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_x = 'day', chart_y = 'topic', chart_value = 'percent_of_peak', chart_grid_size = 365, chart_image_width = 1600;

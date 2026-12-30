-- The 100 topics of English Wikipedia that grew the most over the last 12 full months, as a heatmap. A row per page, the largest growth on top, and a column per day.
-- The growth, before the title, is the views of the 12 months divided by the views of the 12 months before.
-- The colour is the views in the day as a percentage of the best day of the same page.
--
-- Only pages with at least 2 million views now and 100 thousand before: a spike in a minor topic does not count, and neither does a page that is new.
-- The main page, the service pages and the requests without a title are not topics, so they are left out.
-- The pages are chosen from the by_month projection; the days are then a primary key lookup on 100 paths.
-- The months are in subqueries so that the projection is used: a bare today() in the condition prevents it.
WITH popular AS
(
    SELECT path
    FROM wikistat
    WHERE project = 'en' AND subproject IN ('', 'm')
        AND toStartOfMonth(time) >= (SELECT toStartOfMonth(today()) - INTERVAL 12 MONTH) AND toStartOfMonth(time) < (SELECT toStartOfMonth(today()))
        AND path NOT IN ('Main_Page', '-', '.xxx')
        AND NOT match(path, '^(Special|Wikipedia|Wiktionary|Portal|File|Help|Category|Template|User|Talk|User_talk|Wikipedia_talk):')
    GROUP BY path
    HAVING sum(hits) >= 2000000
),
top AS
(
    SELECT path
    FROM
    (
        SELECT path, toStartOfMonth(time) AS month, sum(hits) AS views
        FROM wikistat
        WHERE project = 'en' AND subproject IN ('', 'm')
            AND toStartOfMonth(time) >= (SELECT toStartOfMonth(today()) - INTERVAL 24 MONTH) AND toStartOfMonth(time) < (SELECT toStartOfMonth(today()))
            AND path IN (SELECT path FROM popular)
        GROUP BY path, month
    )
    GROUP BY path
    HAVING sumIf(views, month < toStartOfMonth(today()) - INTERVAL 12 MONTH) >= 100000
    ORDER BY sumIf(views, month >= toStartOfMonth(today()) - INTERVAL 12 MONTH) / sumIf(views, month < toStartOfMonth(today()) - INTERVAL 12 MONTH) DESC
    LIMIT 100
)
SELECT day, '×' || toString(round(growth, 1)) || ' ' || substringUTF8(replaceAll(path, '_', ' '), 1, 50) AS topic, round(100 * views / peak, 4) AS percent_of_peak
FROM
(
    SELECT path, toDate(time) AS day, sum(hits) AS views, day >= toStartOfMonth(today()) - INTERVAL 12 MONTH AS recent,
        sumIf(views, recent) OVER (PARTITION BY path) / sumIf(views, NOT recent) OVER (PARTITION BY path) AS growth,
        maxIf(views, recent) OVER (PARTITION BY path) AS peak
    FROM wikistat
    WHERE project = 'en' AND subproject IN ('', 'm') AND time >= toStartOfMonth(today()) - INTERVAL 24 MONTH AND time < toStartOfMonth(today()) AND path IN (SELECT path FROM top)
    GROUP BY path, day
)
WHERE recent
ORDER BY growth DESC, path, day
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_x = 'day', chart_y = 'topic', chart_value = 'percent_of_peak', chart_grid_size = 366, chart_image_width = 1600;

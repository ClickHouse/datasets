-- The rise of Korean and Chinese comics: series started per year by type, since 1990.
--
-- year is when publication began. `other` is MangaBaka's catch-all type (36,903 active series, 96%
-- of them Japanese) and is left out of the columns.
SELECT
    year,
    countIf(type = 'manga') AS manga,
    countIf(type = 'manhwa') AS manhwa,
    countIf(type = 'manhua') AS manhua,
    countIf(type = 'novel') AS novels,
    countIf(type = 'oel') AS oel,
    round(countIf(type IN ('manhwa', 'manhua')) / countIf(type IN ('manga', 'manhwa', 'manhua')), 3) AS korean_chinese_share
FROM mangabaka_series
WHERE state = 'active' AND year BETWEEN 1990 AND toYear(today()) - 1
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'manga, manhwa, manhua, novels, oel';

-- The most talkative programmes: words captioned and captioned hours, from the programme table alone
SELECT identifier, station, show, show_start, round(blocks / 6, 1) AS captioned_hours, words,
    round(words / (blocks * 10)) AS words_per_minute
FROM datasets.gdelt_tv_shows
ORDER BY words DESC
LIMIT 1000;

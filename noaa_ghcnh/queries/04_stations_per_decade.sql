-- Number of reporting stations and observations per decade since 1901.
SELECT toStartOfInterval(toDate(timestamp), INTERVAL 10 YEAR) AS decade, uniq(station) AS stations, count() AS observations FROM ghcnh GROUP BY decade ORDER BY decade;

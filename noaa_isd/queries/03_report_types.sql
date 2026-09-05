-- Observation report types (synop, metar, ...) by decade.
SELECT toStartOfInterval(toDate(timestamp), INTERVAL 10 YEAR) AS decade, report_type, count() AS c FROM isd GROUP BY decade, report_type ORDER BY decade, c DESC LIMIT 3 BY decade;

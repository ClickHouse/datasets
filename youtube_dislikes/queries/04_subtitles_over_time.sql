-- Share of videos with subtitles by upload month.
SELECT toStartOfMonth(upload_date) AS month, round(countIf(has_subtitles) / count(), 3) AS percent_subtitles
FROM youtube WHERE upload_date >= '2006-01-01' GROUP BY month ORDER BY month;

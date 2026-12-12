-- Videos uploaded per month and unique uploaders (note the spike during the pandemic).
SELECT toStartOfMonth(upload_date) AS month, uniq(uploader_id) AS uploaders, count() AS videos, sum(view_count) AS views
FROM youtube WHERE upload_date >= '2005-01-01' AND upload_date <= today() GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'videos, uploaders';

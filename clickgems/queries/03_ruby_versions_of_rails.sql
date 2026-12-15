-- The Ruby versions Rails is installed on, month by month. The client reports its full Ruby version; the first two components are kept here.
SELECT toStartOfMonth(date) AS month, arrayStringConcat(arraySlice(splitByChar('.', ruby), 1, 2), '.') AS ruby_minor, sum(count) AS downloads
FROM clickgems_downloads_per_day_by_version_by_ruby
WHERE gem = 'rails' AND ruby != ''
GROUP BY month, ruby_minor
ORDER BY month, downloads DESC;

-- The most downloaded gems since mid-2017. One row per gem, so this reads two hundred thousand rows rather than hundreds of billions.
SELECT gem, sum(count) AS downloads
FROM clickgems_downloads_total
GROUP BY gem
ORDER BY downloads DESC
LIMIT 1000;

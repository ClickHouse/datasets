-- Native gems by platform: nokogiri ships prebuilt binaries for each, and the ruby platform is the source build. The rise of arm64 is visible year by year.
SELECT toYear(date) AS year, platform, sum(count) AS downloads
FROM clickgems_downloads_per_day_by_version_by_platform
WHERE gem = 'nokogiri'
GROUP BY year, platform
ORDER BY year, downloads DESC;

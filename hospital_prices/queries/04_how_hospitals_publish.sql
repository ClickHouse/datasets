-- How hospitals publish: the layout and template version of every file in the latest run, and
-- how big they are.
--
-- The CMS template has three layouts. Wide CSV puts every payer and plan in its own columns, so a
-- hospital with a hundred contracts writes four hundred columns; tall CSV and JSON write a row per
-- contract instead. 'unsupported' is everything that is not one of them - a layout of the
-- hospital's own, a spreadsheet of contract tables, an HTML page where the file should be - and
-- hospital_prices_files.error says what.
SELECT
    format,
    version,
    count() AS files,
    sum(rows) AS rows,
    formatReadableSize(sum(bytes)) AS downloaded,
    formatReadableSize(max(bytes)) AS largest
FROM hospital_prices_files FINAL
WHERE sha256 IN (
    SELECT argMax(sha256, fetched_at) FROM hospital_prices_fetches
    WHERE run_date = (SELECT max(run_date) FROM hospital_prices_fetches) AND sha256 != ''
    GROUP BY url)
GROUP BY format, version
ORDER BY files DESC;

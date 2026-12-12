-- How many snapshots are loaded for each year, and from how many places. Inside Airbnb collects
-- most areas quarterly, and the live site offers only the last year of them; everything older here
-- was found through copies of the site in the Internet Archive and is still on Inside Airbnb's
-- server.
--
-- `missing` counts files an old page linked to that the server no longer has.
SELECT
    toYear(snapshot_date) AS year,
    uniqExact(area) AS areas,
    uniqExactIf((area, snapshot_date), status = 'loaded') AS snapshots,
    sumIf(rows, file = 'listings' AND status = 'loaded') AS listing_rows,
    sumIf(rows, file = 'calendar' AND status = 'loaded') AS calendar_nights,
    countIf(status = 'missing') AS missing_files
FROM inside_airbnb_files FINAL
GROUP BY year
ORDER BY year;

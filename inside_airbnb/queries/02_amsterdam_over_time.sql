-- Amsterdam's short-let market, one row per snapshot. Each snapshot is a census of the listings
-- live that day, so the series shows the city's regulation and the pandemic in the counts, and
-- the change in what a night costs.
--
-- Prices are in euros although the source writes them with a dollar sign. The median ignores
-- listings with no price, a share that grows in recent snapshots.
SELECT
    snapshot_date,
    count() AS listings,
    countIf(room_type = 'Entire home/apt') AS entire_homes,
    round(100 * entire_homes / listings, 1) AS pct_entire,
    uniqExact(host_id) AS hosts,
    round(median(price)) AS median_price,
    round(100 * countIf(price IS NULL) / listings, 1) AS pct_unpriced
FROM inside_airbnb_listings
WHERE area = 'the-netherlands/north-holland/amsterdam'
GROUP BY snapshot_date
ORDER BY snapshot_date;

-- How much of each city is let by hosts with ten or more listings. A host with one flat is the
-- home-sharing Airbnb advertises; a host with fifty is a letting business, and this is the
-- measure housing researchers use for the difference.
--
-- `calculated_host_listings_count` is Inside Airbnb's own count of the host's listings in the same
-- area and snapshot. Only each area's newest snapshot is used, and only areas with at least a
-- thousand listings.
WITH latest AS (
    SELECT area, max(snapshot_date) AS snapshot_date FROM inside_airbnb_listings GROUP BY area
)
SELECT
    area,
    snapshot_date,
    count() AS listings,
    round(100 * countIf(calculated_host_listings_count >= 10) / listings, 1) AS pct_by_10plus_hosts,
    round(100 * countIf(calculated_host_listings_count = 1) / listings, 1) AS pct_single_listing_hosts
FROM inside_airbnb_listings
WHERE (area, snapshot_date) IN (SELECT area, snapshot_date FROM latest)
GROUP BY area, snapshot_date
HAVING listings >= 1000
ORDER BY pct_by_10plus_hosts DESC
LIMIT 1000;

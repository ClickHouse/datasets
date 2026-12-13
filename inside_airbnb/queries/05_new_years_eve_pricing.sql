-- What a night costs on New Year's Eve against an ordinary night a week later. Every snapshot
-- from before mid-2025 carries the asking price of each of the next 365 nights, so the premium for
-- a single date can be read for every city and every year.
--
-- Same listings, same snapshot: the ratio is per listing, then the median taken, so a city's mix
-- of flats and villas does not distort it. Each year uses the last snapshot taken before December.
WITH nights AS (
    SELECT area, snapshot_date, listing_id,
           anyIf(price, toMonth(date) = 12 AND toDayOfMonth(date) = 31) AS nye,
           anyIf(price, toMonth(date) = 1 AND toDayOfMonth(date) = 7) AS week_later
    FROM inside_airbnb_calendar
    WHERE price > 0 AND toMonth(snapshot_date) BETWEEN 7 AND 11
      AND ((toMonth(date) = 12 AND toDayOfMonth(date) = 31) OR (toMonth(date) = 1 AND toDayOfMonth(date) = 7))
    GROUP BY area, snapshot_date, listing_id
    HAVING nye > 0 AND week_later > 0
),
last_before_december AS (
    SELECT area, toYear(snapshot_date) AS year, max(snapshot_date) AS last_snapshot
    FROM nights GROUP BY area, year
)
SELECT
    area,
    toYear(snapshot_date) AS year,
    count() AS listings,
    round(median(nye / week_later), 2) AS nye_premium
FROM nights
WHERE (area, snapshot_date) IN (SELECT area, last_snapshot FROM last_before_december)
GROUP BY area, year
HAVING listings >= 500
ORDER BY nye_premium DESC
LIMIT 1000;

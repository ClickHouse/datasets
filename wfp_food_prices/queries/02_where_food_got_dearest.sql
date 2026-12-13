-- Where food prices rose most since 2019, in local currency and in dollars. For every series
-- (market, commodity, unit, price type) with a price in both 2019 and the last twelve months,
-- the newer average is divided by the 2019 one, and each country gets the median.
--
-- The two columns tell different stories. A currency collapse shows as a large local multiple and
-- a flat dollar one - Syria, 22 times in pounds and unchanged in dollars - while Sudan's war shows
-- in both.
WITH series AS (
    SELECT
        country_iso3,
        avgIf(price, toYear(date) = 2019) AS local_then,
        avgIf(price, date >= today() - INTERVAL 12 MONTH) AS local_now,
        avgIf(usd_price, toYear(date) = 2019) AS usd_then,
        avgIf(usd_price, date >= today() - INTERVAL 12 MONTH) AS usd_now
    FROM wfp_food_prices
    WHERE price_flag = 'actual' AND category != 'non-food'
    GROUP BY country_iso3, market_id, commodity_id, unit, price_type, currency
    HAVING local_then > 0 AND local_now > 0
)
SELECT
    country_iso3,
    count() AS series,
    round(median(local_now / local_then), 1) AS local_multiple,
    round(median(usd_now / usd_then), 2) AS usd_multiple
FROM series
GROUP BY country_iso3
HAVING series >= 20
ORDER BY local_multiple DESC
LIMIT 1000;

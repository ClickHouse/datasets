-- Airbnb listings by country and room type, from the nested address document.
SELECT
    data.address.country::String AS country,
    data.room_type::String AS room_type,
    count() AS listings,
    round(median(toFloat64OrZero(data.price.`$numberDecimal`::String))) AS median_price
FROM mongodb_samples
WHERE collection = 'listingsAndReviews' AND country != ''
GROUP BY country, room_type
ORDER BY listings DESC
LIMIT 25;

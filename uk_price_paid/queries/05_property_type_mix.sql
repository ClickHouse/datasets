-- Share of property types sold and their median price, by decade.
SELECT toStartOfInterval(date, INTERVAL 10 YEAR) AS decade, type, count() AS sales, median(price) AS median_price FROM uk_price_paid GROUP BY decade, type ORDER BY decade, sales DESC;

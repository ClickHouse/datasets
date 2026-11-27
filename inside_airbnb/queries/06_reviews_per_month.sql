-- Guest reviews written each month, across every area. Reviews are the closest thing the data
-- has to a count of stays - Inside Airbnb's own occupancy model assumes about half of guests leave
-- one - so the curve shows the pandemic's collapse in the spring of 2020 and the recovery after.
--
-- FINAL collapses the copies of a review carried by successive snapshots. A review attached to
-- several listings of one host counts once per listing, as Airbnb shows it.
SELECT
    toStartOfMonth(date) AS month,
    count() AS reviews,
    bar(reviews, 0, 4000000, 60) AS chart
FROM inside_airbnb_reviews FINAL
WHERE date >= '2012-01-01'
GROUP BY month
ORDER BY month;

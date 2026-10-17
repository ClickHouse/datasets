-- The whole corpus as a histogram, which is what a billion draws from 413 overlapping Gaussians
-- actually looks like: a broad hump from the tropics with a cold shoulder from the 27 stations
-- whose mean is below zero.
SELECT toInt32(temperature) AS degrees,
       count() AS measurements,
       bar(count(), 0, 40000000, 60) AS histogram
FROM one_billion_row_challenge
WHERE temperature BETWEEN -40 AND 60
GROUP BY degrees
ORDER BY degrees;

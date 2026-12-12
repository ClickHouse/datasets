-- Number of measurements per day: the growth of the network.
SELECT date, count() AS measurements FROM sensors WHERE toDayOfMonth(date) = 1 GROUP BY date ORDER BY date
FORMAT Chart;

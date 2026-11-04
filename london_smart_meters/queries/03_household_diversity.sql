-- How different are households from each other? Very. The grid is sized for the sum of these
-- curves and the sum is far smoother than any of them - which is the whole economic argument for
-- a shared network rather than a battery in every house.
SELECT round(annual_kwh) AS annual_kwh,
       count() AS households
FROM (
    SELECT household, sum(kwh) * 365.0 / uniqExact(toDate(time)) AS annual_kwh
    FROM london_smart_meters
    WHERE kwh IS NOT NULL
    GROUP BY household
    HAVING uniqExact(toDate(time)) > 300
)
GROUP BY annual_kwh
ORDER BY annual_kwh
LIMIT 1000;

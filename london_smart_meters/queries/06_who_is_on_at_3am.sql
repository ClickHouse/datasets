-- Baseload, household by household: the median half hour between two and five in the morning,
-- when almost nothing is deliberately switched on. What is left is fridges, freezers, routers,
-- standby lights and whatever else never turns off - and for the top of this list it is two
-- hundred watts, running all night, every night.
SELECT round(overnight_watts) AS overnight_watts,
       count() AS households
FROM (
    SELECT household, quantile(0.5)(kwh) * 2000 AS overnight_watts
    FROM london_smart_meters
    WHERE kwh IS NOT NULL AND toHour(time) BETWEEN 2 AND 4
    GROUP BY household
    HAVING count() > 1000
)
GROUP BY overnight_watts
ORDER BY overnight_watts
LIMIT 1000;

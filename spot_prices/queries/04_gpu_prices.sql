-- What GPU capacity cost through the 2023 AI rush, by month.
--
-- Note the parentheses around the two LIKEs: AND binds tighter than OR, and without them this
-- silently becomes "every p-type, plus every g-type at any price".
SELECT
    toStartOfMonth(date) AS month,
    instance_type,
    round(avg(price), 3) AS avg_price,
    round(avg(savings_pct)) AS avg_saving_pct
FROM spot_prices
WHERE cloud = 'aws' AND observation = 'snapshot'
  AND (instance_type LIKE 'p4d%' OR instance_type LIKE 'p5%' OR instance_type LIKE 'g5.12%')
GROUP BY month, instance_type
ORDER BY instance_type, month
FORMAT Chart
SETTINGS chart_series = 'instance_type', chart_y = 'avg_price';

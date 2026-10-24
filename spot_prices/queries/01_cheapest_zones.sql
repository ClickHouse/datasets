-- The cheapest availability zones for one instance type, at the most recent AWS snapshot,
-- with what the provider says you are saving and how likely it is to be taken away again.
SELECT
    region,
    zone,
    price,
    on_demand_price,
    round(savings_pct) AS saving_pct,
    interruption_frequency AS risk_bucket
FROM datasets.spot_prices
WHERE cloud = 'aws' AND observation = 'snapshot' AND instance_type = 'm5.2xlarge'
  AND time = (SELECT max(time) FROM datasets.spot_prices WHERE cloud = 'aws' AND observation = 'snapshot')
ORDER BY price
LIMIT 20;

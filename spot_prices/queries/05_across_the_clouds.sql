-- The same shape of machine on all three clouds, over the window where all three were collected.
--
-- Note the names: Azure's tier is split out into `instance_tier`, so the type is `D8s_v3` and
-- not `Standard_D8s_v3`. These are not identical hardware - this compares what each market
-- charged for roughly eight cores, not a benchmark result.
SELECT
    cloud,
    instance_type,
    count() AS observations,
    round(avg(price), 4) AS avg_spot,
    round(avg(on_demand_price), 4) AS avg_on_demand,
    round(100 * (1 - avg(price) / avg(on_demand_price)), 1) AS discount_pct
FROM datasets.spot_prices
WHERE observation = 'snapshot' AND on_demand_price > 0
  AND instance_type IN ('m5.2xlarge', 'D8s_v3', 'n2-standard-8')
GROUP BY cloud, instance_type
ORDER BY cloud;

-- Do you pay for reliability? SpotLake publishes an interruption-frequency bucket alongside the
-- price, so the discount can be read against the risk of losing the machine.
--
-- -1 is the source's own "not reported" and is excluded rather than treated as zero risk.
SELECT
    interruption_frequency AS risk_bucket,
    count() AS observations,
    round(avg(100 * (1 - price / on_demand_price)), 1) AS avg_discount_pct,
    uniqExact(instance_type) AS instance_types
FROM datasets.spot_prices
WHERE cloud = 'aws' AND observation = 'snapshot'
  AND interruption_frequency >= 0 AND on_demand_price > 0 AND price > 0
GROUP BY risk_bucket
ORDER BY risk_bucket;

-- What AWS's November 2017 pricing change did to the data.
--
-- Spot was a real auction until then and the clearing price moved constantly; AWS replaced
-- bidding with prices that "adjust gradually", and the number of price-change events collapses
-- fiftyfold in six weeks. Nothing about demand changed that December - the mechanism did. It is
-- the clearest reason in this dataset not to read a count of events as a measure of the market.
SELECT
    toStartOfMonth(date) AS month,
    count() AS price_changes,
    uniqExact(instance_type) AS instance_types,
    round(count() / uniqExact(instance_type)) AS changes_per_type
FROM datasets.spot_prices
WHERE cloud = 'aws' AND observation = 'event'
  AND date BETWEEN '2017-06-01' AND '2018-06-30'
GROUP BY month
ORDER BY month;

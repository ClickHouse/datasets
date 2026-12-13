-- The hubs of the human interactome: proteins with the most distinct physical interaction partners,
-- and how many papers those interactions rest on.
SELECT
    symbol,
    uniqExact(partner) AS partners,
    uniqExact(publication) AS papers,
    round(countIf(throughput = 'Low Throughput') / count() * 100, 1) AS pct_low_throughput
FROM
(
    SELECT symbol_a AS symbol, symbol_b AS partner, publication, throughput
    FROM datasets.biogrid_interactions
    WHERE tax_id_a = 9606 AND tax_id_b = 9606 AND experimental_system_type = 'physical' AND symbol_a != symbol_b
    UNION ALL
    SELECT symbol_b, symbol_a, publication, throughput
    FROM datasets.biogrid_interactions
    WHERE tax_id_a = 9606 AND tax_id_b = 9606 AND experimental_system_type = 'physical' AND symbol_a != symbol_b
)
GROUP BY symbol
ORDER BY partners DESC
LIMIT 1000;

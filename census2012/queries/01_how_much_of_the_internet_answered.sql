-- How much of the IPv4 space was alive in 2012, by /8. The census pinged every address repeatedly,
-- so this counts addresses that answered at least once against addresses probed at all - not a
-- response rate per probe, which would be lower and mostly a statement about how often each block
-- was revisited.
SELECT
    bitShiftRight(toUInt32(ip), 24) AS block,
    uniqExact(ip) AS addresses_probed,
    uniqExactIf(ip, kind = 'alive') AS answered,
    round(100 * answered / addresses_probed, 1) AS pct,
    bar(answered / addresses_probed, 0, 1, 40) AS chart
FROM census2012_icmp_ping
GROUP BY block
ORDER BY pct DESC
LIMIT 1000;

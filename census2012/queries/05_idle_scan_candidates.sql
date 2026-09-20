-- A host whose IP ID counter simply increments leaks how much traffic it is sending to anyone who
-- can probe it twice - which is what makes Nmap's idle scan possible. This is where those hosts
-- were, by /8.
SELECT
    bitShiftRight(toUInt32(ip), 24) AS block,
    countIf(id_class = 'Incremental') AS incremental,
    count() AS fingerprinted,
    round(100 * incremental / fingerprinted, 1) AS pct
FROM census2012_ip_id_sequence
GROUP BY block
HAVING fingerprinted > 1000
ORDER BY pct DESC
LIMIT 25;

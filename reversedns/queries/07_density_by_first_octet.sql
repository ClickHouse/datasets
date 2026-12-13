-- How well named each /8 is. A /8 holds 16,777,216 addresses; the fraction of them that answered
-- with a name is a rough proxy for what the block is used for - residential access networks name
-- nearly every address, while blocks full of cloud and transit leave most of them unnamed.
SELECT toUInt8(bitShiftRight(toUInt32(ip), 24)) AS octet,
       concat(toString(octet), '.0.0.0/8') AS block,
       countIf(status = 0 AND domain != '') AS named,
       round(100 * named / 16777216, 1) AS pct_of_block
FROM reversedns
GROUP BY octet
ORDER BY named DESC
LIMIT 1000;

-- How the IPv4 address space is registered, from the RIRs' own inetnum objects: how much each
-- registry accounts for and in what state. The addresses are counted from the ranges rather than
-- from the prefixes, so a range that is not a clean CIDR block still counts correctly.
SELECT
    rir,
    status,
    count() AS objects,
    formatReadableQuantity(sum(toUInt64(toIPv4OrDefault(end_address)) - toUInt64(toIPv4OrDefault(start_address)) + 1)) AS addresses
FROM openintel_rir_whois
WHERE af = 4 AND date = (SELECT max(date) FROM openintel_rir_whois)
GROUP BY rir, status
ORDER BY sum(toUInt64(toIPv4OrDefault(end_address)) - toUInt64(toIPv4OrDefault(start_address)) + 1) DESC
LIMIT 25;

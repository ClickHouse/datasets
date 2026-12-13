-- Which networks the popular Web resolves into. OpenINTEL annotates every address it sees with the
-- autonomous system announcing it, so this needs no external BGP data.
SELECT
    `as` AS asn,
    any(as_full) AS name,
    uniqExact(query_name) AS domains,
    uniqExact(ip4_address) AS addresses
FROM openintel_fdns
WHERE source = 'tranco' AND response_type = 'A' AND `as` != ''
  AND date = (SELECT max(date) FROM openintel_fdns WHERE source = 'tranco')
GROUP BY asn
ORDER BY domains DESC
LIMIT 1000;

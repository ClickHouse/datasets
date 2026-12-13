-- How many distinct networks each country's addresses belong to, as iptoasn labels them.
SELECT country, uniqExact(asn) AS ases, count() AS ranges
FROM ip2asn_ranges
WHERE snapshot_date = (SELECT max(snapshot_date) FROM ip2asn_ranges) AND asn != 0
GROUP BY country ORDER BY ases DESC LIMIT 1000;

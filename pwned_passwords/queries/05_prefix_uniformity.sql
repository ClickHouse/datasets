-- SHA-1 spreads evenly, so every one of the 1,048,576 prefixes holds about the same number of hashes.
-- A prefix far from the mean would mean a hole in the load rather than anything about the data.
SELECT substring(hash, 1, 2) AS prefix, count() AS hashes
FROM pwned_passwords
GROUP BY prefix
ORDER BY hashes
LIMIT 1000
UNION ALL
SELECT 'MEAN', toUInt64(avg(c)) FROM (SELECT count() AS c FROM pwned_passwords GROUP BY substring(hash, 1, 2));

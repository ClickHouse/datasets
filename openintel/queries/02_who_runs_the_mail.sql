-- Who handles the mail of the popular Web. An MX record names a host, and the host's domain is the
-- provider, so trimming the MX target back to its registrable part is a decent census of the mail
-- market - and shows how much of it is three companies.
SELECT
    arrayStringConcat(arraySlice(splitByChar('.', mx_address), -3, 2), '.') AS provider,
    uniqExact(query_name) AS domains
FROM openintel_fdns
WHERE source = 'tranco' AND response_type = 'MX' AND mx_address != ''
  AND date = (SELECT max(date) FROM openintel_fdns WHERE source = 'tranco')
GROUP BY provider
ORDER BY domains DESC
LIMIT 1000;

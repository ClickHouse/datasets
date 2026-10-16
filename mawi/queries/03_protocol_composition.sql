-- What the traffic was made of, by year: the rise of HTTPS and the collapse of everything else.
-- depth = 3 is the application layer; parent separates the TCP and UDP branches.
SELECT toStartOfYear(t.start_time) AS year, p.protocol, p.parent,
       round(avg(p.bytes_pct), 2) AS pct_of_ip_bytes
FROM mawi_protocols AS p
INNER JOIN mawi_traces AS t ON p.samplepoint = t.samplepoint AND p.trace_id = t.trace_id
WHERE p.depth = 3 AND p.protocol IN ('http', 'https', 'dns', 'smtp', 'ftp', 'ssh')
GROUP BY year, p.protocol, p.parent
HAVING pct_of_ip_bytes > 0.01
ORDER BY year, pct_of_ip_bytes DESC;

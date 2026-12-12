-- IPv6 as a share of bytes on a real transit link, which is a harder number to find than it
-- should be.
SELECT toStartOfYear(t.start_time) AS year, round(avg(p.bytes_pct), 3) AS ipv6_pct_of_bytes
FROM mawi_protocols AS p
INNER JOIN mawi_traces AS t ON p.samplepoint = t.samplepoint AND p.trace_id = t.trace_id
WHERE p.protocol = 'ip6' AND p.depth = 1
GROUP BY year ORDER BY year
FORMAT Chart;

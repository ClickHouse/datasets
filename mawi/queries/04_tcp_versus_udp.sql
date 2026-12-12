-- The transport layer over time. UDP's share climbing after 2020 is QUIC.
SELECT toStartOfYear(t.start_time) AS year,
       round(avgIf(p.bytes_pct, p.protocol = 'tcp'), 2) AS tcp_pct,
       round(avgIf(p.bytes_pct, p.protocol = 'udp'), 2) AS udp_pct,
       round(avgIf(p.bytes_pct, p.protocol = 'icmp'), 2) AS icmp_pct
FROM mawi_protocols AS p
INNER JOIN mawi_traces AS t ON p.samplepoint = t.samplepoint AND p.trace_id = t.trace_id
WHERE p.depth = 2 AND p.parent = 'ip'
GROUP BY year ORDER BY year
FORMAT Chart;

-- The same link, measured the same way, for twenty-seven years.
SELECT toStartOfYear(start_time) AS year, samplepoint,
       count() AS traces,
       round(avg(avg_rate_mbps), 1) AS avg_mbps,
       round(max(avg_rate_mbps), 1) AS peak_mbps,
       round(sum(packets) / 1e9, 2) AS billion_packets
FROM mawi_traces GROUP BY year, samplepoint ORDER BY year, samplepoint
FORMAT Chart
SETTINGS chart_y = 'avg_mbps', chart_series = 'samplepoint';

-- Coverage by sample point.
SELECT samplepoint, count() AS traces, min(start_time) AS first, max(start_time) AS last,
       round(avg(total_seconds)) AS avg_trace_seconds
FROM mawi_traces GROUP BY samplepoint ORDER BY samplepoint;

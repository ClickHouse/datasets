-- The tools that the agents call most, and in how many traces.
SELECT
    call.name AS tool,
    count() AS calls,
    uniqExact(trace_id) AS traces,
    round(avg(length(call.arguments))) AS avg_argument_bytes
FROM commontraces_messages
ARRAY JOIN tool_calls AS call
GROUP BY tool
ORDER BY calls DESC
LIMIT 1000;

-- One session from beginning to end: fixing AirDrop on a Mac.
SELECT
    step,
    role,
    tool_name,
    content,
    reasoning,
    arrayMap(c -> (c.name, c.arguments), tool_calls) AS calls
FROM commontraces_messages
WHERE trace_id = 'rge4ks8c5y'
ORDER BY step;

-- The programs that agents start from the shell: the first word of the command, after any `cd ... &&`.
SELECT
    extract(replaceRegexpOne(JSONExtractString(call.arguments, 'command'), '^\\s*cd [^&;\\n]+(&&|;|\\n)\\s*', ''), '^\\s*([\\w./-]+)') AS program,
    count() AS calls,
    uniqExact(trace_id) AS traces
FROM commontraces_messages
ARRAY JOIN tool_calls AS call
WHERE lower(call.name) IN ('bash', 'shell', 'shell_command', 'run_command') AND program != ''
GROUP BY program
ORDER BY traces DESC, calls DESC
LIMIT 1000;

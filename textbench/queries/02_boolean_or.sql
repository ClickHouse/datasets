-- Any of five tokens, across the whole corpus. The OR case the benchmark measures.
SELECT count()
FROM textbench
WHERE hasAnyTokens(Body, ['error', 'exception', 'failed', 'timeout', 'refused']);

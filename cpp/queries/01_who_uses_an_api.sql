-- Repositories whose C or C++ code calls an API. The text index finds the files; grouping by repository counts each project once.
-- The index splits on non-alphanumerics, so `io_uring_submit` is three tokens and hasToken() refuses it:
-- hasAllTokens() finds the files that have all three out of the index, and position() keeps those where they form the identifier.
SELECT org, repo, count() AS files
FROM cpp
WHERE hasAllTokens(content, 'io_uring_submit') AND position(content, 'io_uring_submit') > 0
GROUP BY org, repo
ORDER BY files DESC
LIMIT 1000;

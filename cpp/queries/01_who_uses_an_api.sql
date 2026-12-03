-- Repositories whose C or C++ code calls an API. The text index finds the files; grouping by repository counts each project once.
SELECT org, repo, count() AS files
FROM cpp
WHERE hasToken(content, 'io_uring_submit')
GROUP BY org, repo
ORDER BY files DESC
LIMIT 20;

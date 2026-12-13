-- The largest repositories by uncompressed size of the default branch.
SELECT repo, files, formatReadableSize(total_size) AS size, default_branch FROM github_repositories FINAL WHERE status = 'ok' ORDER BY total_size DESC LIMIT 1000;

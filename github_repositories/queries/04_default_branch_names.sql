-- Default branch names.
SELECT default_branch, count() AS repos FROM github_repositories FINAL WHERE status = 'ok' GROUP BY default_branch ORDER BY repos DESC LIMIT 1000;

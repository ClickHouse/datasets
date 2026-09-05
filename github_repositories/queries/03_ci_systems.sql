-- Which CI systems do popular repositories use (by the presence of well-known config files).
SELECT multiIf(path LIKE '.github/workflows/%', 'GitHub Actions', path = '.travis.yml', 'Travis', path = '.gitlab-ci.yml', 'GitLab CI', path = 'Jenkinsfile', 'Jenkins', path = '.circleci/config.yml', 'CircleCI', path LIKE 'azure-pipelines%', 'Azure Pipelines', 'other') AS ci, uniq(repo) AS repos
FROM github_repository_files WHERE ci != 'other' GROUP BY ci ORDER BY repos DESC;

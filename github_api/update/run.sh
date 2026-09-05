#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 * * *
# timeout: 20h
# Fetches repository and user metadata from api.github.com for the repositories starred and the users active
# yesterday (from the github_events table), rotating through the tokens in GITHUB_TOKENS.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl parallel
create_tables
[ -n "${GITHUB_TOKENS:-}" ] || die "GITHUB_TOKENS is not configured"
cd "$WORK_DIR"
tr ',' '\n' <<<"$GITHUB_TOKENS" | grep . > tokens.txt
ntok="$(wc -l < tokens.txt)"
mkdir -p repos users
ch_query "SELECT repo_name FROM \`$DB\`.github_events WHERE created_at::Date = yesterday() AND event_type = 'WatchEvent' GROUP BY repo_name ORDER BY count() DESC LIMIT ${GITHUB_API_MAX_REPOS:-20000}" > repos.tsv
ch_query "SELECT actor_login FROM \`$DB\`.github_events WHERE created_at::Date = yesterday() GROUP BY actor_login HAVING count() >= 10 ORDER BY count() DESC LIMIT ${GITHUB_API_MAX_USERS:-20000}" > users.tsv
log "fetching $(wc -l < repos.tsv) repositories and $(wc -l < users.tsv) users with $ntok tokens"
: > commands
clickhouse local --query "SELECT format(
    'while true; do curl -sSg \"https://api.github.com/repos/{0}\" -H \"Authorization: Bearer {1}\" > repos/{2}.json; grep -q ''\"status\": \"403\"'' repos/{2}.json && sleep 300 && continue; break; done',
    repo, token, replaceAll(repo, '/', '@'))
FROM (SELECT (row_number() OVER ()) % $ntok AS n, repo FROM file('repos.tsv', TSV, 'repo String')) AS t1
INNER JOIN (SELECT (row_number() OVER ()) - 1 AS n, token FROM file('tokens.txt', LineAsString, 'token String')) AS t2 USING n" --output-format LineAsString >> commands
clickhouse local --query "SELECT format(
    'while true; do curl -sSg \"https://api.github.com/users/{0}\" -H \"Authorization: Bearer {1}\" > users/{0}.json; grep -q ''\"status\": \"403\"'' users/{0}.json && sleep 300 && continue; break; done',
    user, token)
FROM (SELECT (row_number() OVER ()) % $ntok AS n, user FROM file('users.tsv', TSV, 'user String')) AS t1
INNER JOIN (SELECT (row_number() OVER ()) - 1 AS n, token FROM file('tokens.txt', LineAsString, 'token String')) AS t2 USING n" --output-format LineAsString >> commands
parallel --jobs $(( ntok * 2 )) < commands
ch_insert_local github_repos "
SELECT now() AS time, id, full_name, owner.id, owner.type, description, fork, created_at, updated_at, pushed_at, homepage, size, stargazers_count, forks_count, subscribers_count,
       language, has_issues, has_projects, has_downloads, has_wiki, has_pages, archived, disabled, is_template, allow_forking, open_issues_count, license.key, topics, default_branch, parent.id, parent.full_name
FROM file('repos/*.json', JSONEachRow, 'id UInt64, full_name String, owner Tuple(type LowCardinality(String), id UInt64), description String, fork Bool, created_at DateTime, updated_at DateTime, pushed_at DateTime, homepage String, size UInt64, stargazers_count UInt32, forks_count UInt32, subscribers_count UInt32, language LowCardinality(String), has_issues Bool, has_projects Bool, has_downloads Bool, has_wiki Bool, has_pages Bool, archived Bool, disabled Bool, is_template Bool, allow_forking Bool, open_issues_count UInt32, license Tuple(key LowCardinality(String)), topics Array(LowCardinality(String)), default_branch LowCardinality(String), parent Tuple(id UInt64, full_name String)')
WHERE full_name != ''" --date_time_input_format best_effort --input_format_skip_unknown_fields 1 --input_format_allow_errors_ratio 0.1 --input_format_allow_errors_num 100000
ch_insert_local github_users "
SELECT now() AS time, * FROM file('users/*.json', JSONEachRow, 'id UInt64, login String, type LowCardinality(String), site_admin Bool, name String, company String, blog String, location String, email String, hireable Bool, bio String, twitter_username String, public_repos Int64, public_gists Int64, followers Int64, following Int64, created_at DateTime, updated_at DateTime')
WHERE login != ''" --date_time_input_format best_effort --input_format_skip_unknown_fields 1 --input_format_allow_errors_ratio 0.1 --input_format_allow_errors_num 100000
rm -rf repos users commands
log "done: $(ch_query "SELECT count() FROM \`$DB\`.github_repos WHERE time >= today()") repos, $(ch_query "SELECT count() FROM \`$DB\`.github_users WHERE time >= today()") users today"

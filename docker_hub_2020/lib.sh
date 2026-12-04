# docker_hub_2020: Lin, Nadi and Khazaei's data set of every Docker Hub repository as of May 2020.
#
# https://zenodo.org/record/3862987 - one file, docker_dataset.sql, 39,393,970,415 bytes: a plain
# PostgreSQL 11 pg_dump of the ten tables behind "A Large-scale Data Set and an Empirical Study of
# Docker Images Hosted on Docker Hub" (ICSME 2020). CC BY 4.0. Schema and miners:
# https://github.com/linncy/icsme2020-docker-study
#
# The record is frozen (one version, 2020-05-28), so the load is: download and check the MD5 Zenodo
# publishes, split the dump into its COPY blocks with split.awk, and load each block into its table
# through a staging table that must hold exactly the block's row count before it replaces the
# table. A table whose row count already matches is left alone, so a re-run after a failure redoes
# only what is missing.
#
# Zenodo serves one connection at about 1 MB/s and honours ranges, so the download is aria2c with
# eight connections (~35 MB/s), resumable. The split needs another 39 GB beside the dump.

DH2020_URL="${DH2020_URL:-https://zenodo.org/api/records/3862987/files/docker_dataset.sql/content}"
DH2020_MD5="ddfa4ba924f5e683a5e5149ee980ad0d"
DH2020_BYTES=39393970415

# The ten tables of the dump, and ours. Order is smallest first, so a broken conversion fails fast.
DH2020_TABLES=(
    "bitbucketuser docker_hub_2020_bitbucket_users"
    "githubuser docker_hub_2020_github_users"
    "repository docker_hub_2020_repositories"
    "dockerhubuser docker_hub_2020_users"
    "build docker_hub_2020_builds"
    "image docker_hub_2020_images"
    "dockerfile docker_hub_2020_dockerfiles"
    "tag docker_hub_2020_tags"
    "commit docker_hub_2020_commits"
    "changedfile docker_hub_2020_changed_files"
)

# SQL fragments for the SELECTs below. The source columns are all read as Nullable(String).
#   ts64 / ts: timestamptz -> DateTime64(6) / DateTime, UTC. pg_dump writes them in the dumping
#     server's local time with an offset (-06 / -07); parseDateTime64BestEffort honours it, throws
#     on anything it cannot read, and passes NULL through.
#   u32 / u64: accurateCast throws on a negative value or an overflow instead of wrapping.
#   bool: PostgreSQL writes t / f; CAST throws on anything else.
#   json: JSONExtract returns an empty value for invalid JSON without a word, so invalid JSON
#     throws instead (if() short-circuits, so throwIf runs only on the bad row).
dh2020_ts64() { echo "parseDateTime64BestEffort($1, 6, 'UTC')"; }
dh2020_ts() { echo "toDateTime(parseDateTime64BestEffort($1, 0, 'UTC'), 'UTC')"; }
dh2020_u32() { echo "accurateCast($1, 'Nullable(UInt32)')"; }
dh2020_u64() { echo "accurateCast($1, 'Nullable(UInt64)')"; }
dh2020_bool() { echo "CAST($1, 'Nullable(Bool)')"; }
dh2020_json() {
    echo "if($1 IS NULL, $3, JSONExtract(if(isValidJSON(assumeNotNull($1)), assumeNotNull($1), toString(throwIf(1, 'invalid JSON in $1'))), '$2'))"
}

# dh2020_select <source table> -> the SELECT list that turns it into our table.
# Output names must be the target's column names: the insert is Native, which matches by name and
# silently drops a column it does not know (see clickhouse-loader-traps).
dh2020_select() {
    case "$1" in
    bitbucketuser) cat <<EOF
username, user_id, user_type, name, $(dh2020_ts created_at) AS created_at
EOF
    ;;
    githubuser) cat <<EOF
username, user_id, user_type, name, company, blog, location, email, hireable, bio,
$(dh2020_u32 public_repos) AS public_repos, $(dh2020_u32 public_gists) AS public_gists,
$(dh2020_u32 followers) AS followers, $(dh2020_u32 following) AS following,
$(dh2020_ts created_at) AS created_at, $(dh2020_ts updated_at) AS updated_at
EOF
    ;;
    repository) cat <<EOF
$(dh2020_u32 repo_id) AS repo_id, repo_name, full_name, repo_location, owner, owner_id, description,
$(dh2020_bool fork) AS fork,
$(dh2020_json branches 'Array(Tuple(name String, commit_sha String))' '[]') AS branches,
$(dh2020_json tags 'Array(Tuple(name String, commit_sha String))' '[]') AS tags,
releases,
$(dh2020_json languages 'Map(String, UInt64)' 'map()') AS languages,
language,
$(dh2020_ts created_at) AS created_at, $(dh2020_ts updated_at) AS updated_at, $(dh2020_ts pushed_at) AS pushed_at,
homepage, $(dh2020_u32 size) AS size, $(dh2020_u32 commits_count) AS commits_count,
$(dh2020_json commits 'Array(UInt32)' '[]') AS commits,
$(dh2020_u32 stargazers_count) AS stargazers_count, $(dh2020_u32 watchers_count) AS watchers_count,
$(dh2020_bool has_issues) AS has_issues, $(dh2020_bool has_projects) AS has_projects,
$(dh2020_bool has_downloads) AS has_downloads, $(dh2020_bool has_wiki) AS has_wiki,
$(dh2020_bool has_pages) AS has_pages, $(dh2020_u32 forks_count) AS forks_count,
$(dh2020_bool archived) AS archived, $(dh2020_bool disabled) AS disabled,
$(dh2020_u32 open_issues_count) AS open_issues_count, license,
$(dh2020_u32 forks) AS forks, $(dh2020_u32 open_issues) AS open_issues, $(dh2020_u32 watchers) AS watchers,
default_branch, $(dh2020_u32 network_count) AS network_count, $(dh2020_u32 subscribers_count) AS subscribers_count
EOF
    ;;
    dockerhubuser) cat <<EOF
username, uid, $(dh2020_ts64 created_at) AS created_at, full_name, location, company, profile_url, type
EOF
    ;;
    build) cat <<EOF
$(dh2020_u32 id) AS id, image_name, build_tag, commit_sha,
$(dh2020_ts created_at) AS created_at, $(dh2020_ts started_at) AS started_at, $(dh2020_ts ended_at) AS ended_at,
source_repo, state, build_code, \`user\` AS \`user\`, uuid
EOF
    ;;
    image) cat <<EOF
image_name, publisher, $(dh2020_ts64 created_at) AS created_at, $(dh2020_ts64 updated_at) AS updated_at,
short_description, source, certification_status, repository_type,
accurateCast(status, 'Nullable(Int16)') AS status,
$(dh2020_bool is_private) AS is_private, $(dh2020_bool is_automated) AS is_automated,
$(dh2020_u32 star_count) AS star_count, $(dh2020_u64 pull_count) AS pull_count,
$(dh2020_bool is_migrated) AS is_migrated, $(dh2020_bool has_starred) AS has_starred,
full_description, $(dh2020_u32 tags_count) AS tags_count,
$(dh2020_json tags 'Array(UInt32)' '[]') AS tags,
$(dh2020_u32 builds_count) AS builds_count,
$(dh2020_json builds 'Array(UInt32)' '[]') AS builds,
latest_dockerfile, $(dh2020_u32 source_repo_id) AS source_repo_id, source_repo,
source_repo_location, source_repo_source
EOF
    ;;
    dockerfile) cat <<EOF
$(dh2020_u32 dockerfile_id) AS dockerfile_id, image_name, content, filename, path,
$(dh2020_u32 repo_id) AS repo_id, repo_name, repo_location, commit_sha, diff,
$(dh2020_ts author_committed_at) AS author_committed_at,
$(dh2020_ts committer_committed_at) AS committer_committed_at, message
EOF
    ;;
    tag) cat <<EOF
$(dh2020_u32 id) AS id, image_name, tag_name, accurateCast(full_size, 'Int64') AS full_size,
$(dh2020_ts64 last_updated) AS last_updated, last_updater_username, last_updater_id, creator_id,
architecture, variant, digest_sha, os, os_features, os_version,
accurateCast(image_size, 'Nullable(Int64)') AS image_size, repository_id, image_id
EOF
    ;;
    commit) cat <<EOF
$(dh2020_u32 commit_id) AS commit_id, commit_sha, $(dh2020_u32 repo_id) AS repo_id,
$(dh2020_json parents 'Array(String)' '[]') AS parents,
message, author_username, committer_username, author_id, committer_id, repo_name, repo_location,
$(dh2020_u32 stats_total) AS stats_total, $(dh2020_u32 stats_additions) AS stats_additions,
$(dh2020_u32 stats_deletions) AS stats_deletions, $(dh2020_u32 changed_file_count) AS changed_file_count,
$(dh2020_json changed_files 'Array(UInt32)' '[]') AS changed_files,
$(dh2020_ts author_committed_at) AS author_committed_at,
$(dh2020_ts committer_committed_at) AS committer_committed_at
EOF
    ;;
    changedfile) cat <<EOF
$(dh2020_u32 changedfile_id) AS changedfile_id, $(dh2020_u32 repo_id) AS repo_id, commit_sha, filename,
status, $(dh2020_u32 additions_count) AS additions_count, $(dh2020_u32 deletions_count) AS deletions_count,
$(dh2020_u32 changes_count) AS changes_count, patch
EOF
    ;;
    *) die "no SELECT for source table $1" ;;
    esac
}

# dh2020_structure <source table> -> 'col Nullable(String), ...' from the COPY block's own column list
dh2020_structure() {
    local f="$DH2020_SPLIT/$1.columns"
    [ -s "$f" ] || die "no column list for $1 ($f)"
    sed 's/.*/`&` Nullable(String)/' "$f" | paste -sd, -
}

dh2020_download() {
    local f="$WORK_DIR/docker_dataset.sql" have
    have="$(stat -c %s "$f" 2>/dev/null || echo 0)"
    if [ "$have" = "$DH2020_BYTES" ] && [ ! -f "$f.aria2" ] && [ -f "$WORK_DIR/md5.ok" ]; then
        log "docker_dataset.sql is here and verified"
        return 0
    fi
    log "downloading docker_dataset.sql (39 GB) from Zenodo"
    aria2c -c -x 8 -s 8 -k 64M --file-allocation=none --max-tries=0 --retry-wait=30 \
        --summary-interval=600 --console-log-level=warn -d "$WORK_DIR" -o docker_dataset.sql \
        "$DH2020_URL" || die "the download failed"
    [ "$(stat -c %s "$f")" = "$DH2020_BYTES" ] || die "docker_dataset.sql is $(stat -c %s "$f") bytes, expected $DH2020_BYTES"
    log "checking the MD5"
    [ "$(md5sum "$f" | cut -d' ' -f1)" = "$DH2020_MD5" ] || die "docker_dataset.sql does not match the MD5 Zenodo publishes"
    touch "$WORK_DIR/md5.ok"
    rm -f "$WORK_DIR/split.ok"
}

dh2020_split() {
    if [ -f "$WORK_DIR/split.ok" ]; then
        log "the dump is already split"
        return 0
    fi
    log "splitting the dump into its COPY blocks"
    rm -rf "$DH2020_SPLIT"; mkdir -p "$DH2020_SPLIT"
    LC_ALL=C awk -v out="$DH2020_SPLIT" -f "$DATASET_DIR/split.awk" "$WORK_DIR/docker_dataset.sql" \
        || die "split.awk failed"
    local pair src
    for pair in "${DH2020_TABLES[@]}"; do
        src="${pair%% *}"
        [ -f "$DH2020_SPLIT/$src.rows" ] || die "the dump has no COPY block for $src"
    done
    [ "$(ls "$DH2020_SPLIT"/*.rows | wc -l)" = "${#DH2020_TABLES[@]}" ] \
        || die "the dump has COPY blocks for tables this loader does not know: $(ls "$DH2020_SPLIT")"
    touch "$WORK_DIR/split.ok"
}

# dh2020_load_table <source table> <our table>
dh2020_load_table() {
    local src="$1" table="$2" n staged
    n="$(cat "$DH2020_SPLIT/$src.rows")"
    if [ "${DH2020_FORCE:-0}" != 1 ] && [ "$(table_rows "$table")" = "$n" ]; then
        log "$table already holds all $n rows"
        return 0
    fi
    log "loading $table: $n rows from $(du -h "$DH2020_SPLIT/$src.tsv" | cut -f1) of $src"
    staged="$(create_staging "$table")"
    # Byte caps on the blocks: patches, READMEs and release lists run to megabytes a row.
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 0 --min_insert_block_size_bytes 268435456)
    if ! ch_insert_local "$staged" "SELECT $(dh2020_select "$src") FROM file('$DH2020_SPLIT/$src.tsv', TabSeparated, '$(dh2020_structure "$src")')" \
            --max_block_size 8192 --input_format_max_block_size_bytes 67108864 \
 --input_format_allow_errors_num 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the insert into $table failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS"
        die "the staging table of $table does not hold the $n rows of $src"; }
    replace_from_staging "$table" "$staged" move
    log "$table: $(table_rows "$table") rows"
}

dh2020_run() {
    DH2020_SPLIT="$WORK_DIR/tables"
    dh2020_download
    dh2020_split
    local pair
    for pair in "${DH2020_TABLES[@]}"; do
        if [ -n "${DH2020_ONLY:-}" ] && [ "${pair%% *}" != "$DH2020_ONLY" ]; then continue; fi
        dh2020_load_table ${pair}
    done
    if [ -z "${DH2020_ONLY:-}" ] && [ "${DH2020_KEEP:-0}" != 1 ]; then
        log "removing the split files; the dump stays for a reload"
        rm -rf "$DH2020_SPLIT"
        rm -f "$WORK_DIR/split.ok"
    fi
}

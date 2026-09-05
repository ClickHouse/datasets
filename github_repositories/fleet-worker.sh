#!/bin/bash
# cloud-init user data for a fleet instance (rendered by populate/run.sh). Takes a random batch of repositories
# from the unprocessed list, downloads each default-branch zip, uploads it to R2, records the file listing
# in the writer, and terminates itself.
set -uo pipefail
REGION="__REGION__"; BATCH_SIZE="__BATCH_SIZE__"; MAX_ZIP_BYTES="__MAX_ZIP_BYTES__"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y >/dev/null && apt-get install -y unzip jq curl >/dev/null
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip && (cd /tmp && unzip -q awscliv2.zip && ./aws/install >/dev/null)
curl -fsSL https://clickhouse.com/ | sh >/dev/null && install -m 0755 clickhouse /usr/local/bin/clickhouse
aws ssm get-parameter --region "$REGION" --with-decryption --name /datasets/config.env --query Parameter.Value --output text > /root/config.env
set -a; source /root/config.env; set +a
R2_ENDPOINT="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"
r2() { AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" AWS_DEFAULT_REGION=auto aws --endpoint-url "$R2_ENDPOINT" s3 "$@"; }
r2api() { AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" AWS_DEFAULT_REGION=auto aws --endpoint-url "$R2_ENDPOINT" s3api "$@"; }
CH=(clickhouse client --host "$CLICKHOUSE_HOST" --port "$CLICKHOUSE_PORT" --user "$CLICKHOUSE_USER" --password "$CLICKHOUSE_PASSWORD")
[ "${CLICKHOUSE_SECURE:-0}" != 1 ] || CH+=(--secure)
DB="${CLICKHOUSE_DATABASE:-datasets}"
PREFIX="raw/github_repositories"
cd /tmp
r2 cp --no-progress "s3://$R2_BUCKET/$PREFIX/unprocessed.txt" unprocessed.txt || shutdown -h now
shuf -n "$BATCH_SIZE" unprocessed.txt > batch.txt
record() { # record <repo> <branch> <status> <zip size> <files> <total size>
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +'%F %T')" "$1" "$2" "$3" "$4" "$5" "$6" | "${CH[@]}" --query "INSERT INTO \`$DB\`.github_repositories (fetched_at, repo, default_branch, status, zip_size, files, total_size) FORMAT TSV"
}
while read -r repo; do
    file="${repo/\//@}.zip"
    r2api head-object --bucket "$R2_BUCKET" --key "$PREFIX/zip/$file" >/dev/null 2>&1 && continue
    branch="$(curl -sS --max-time 30 "https://github.com/${repo}.git/info/refs?service=git-upload-pack" | grep -a -o -P 'symref=HEAD:refs/heads/[^ ]+' | grep -o -P '[^/]+$' | head -n1)"
    if [ -z "$branch" ]; then record "$repo" "" no_branch 0 0 0; continue; fi
    curl -sS -L --max-time 1800 --max-filesize "$MAX_ZIP_BYTES" "https://codeload.github.com/${repo}/zip/refs/heads/${branch}" -o "$file"; rc=$?
    if [ $rc = 63 ]; then record "$repo" "$branch" too_large 0 0 0; rm -f "$file"; continue; fi
    if [ ! -s "$file" ]; then record "$repo" "$branch" empty 0 0 0; rm -f "$file"; continue; fi
    if ! unzip -tq "$file" >/dev/null 2>&1; then record "$repo" "$branch" corrupt "$(stat -c %s "$file")" 0 0; rm -f "$file"; continue; fi
    # unzip -l: "  size  date  time  name"; entries ending with / are directories
    unzip -l "$file" | awk -v repo="$repo" -v t="$(date -u +'%F %T')" 'NR > 3 && $0 !~ /^-/ && $4 != "" && $4 !~ /\/$/ { name = $0; sub(/^ *[0-9]+ +[0-9-]+ +[0-9:]+ +/, "", name); sub(/^[^\/]*\//, "", name); printf "%s\t%s\t%s\t%s\t%s %s\n", t, repo, name, $1, $2, $3 }' \
        | "${CH[@]}" --date_time_input_format best_effort --query "INSERT INTO \`$DB\`.github_repository_files (fetched_at, repo, path, size, modified) FORMAT TSV"
    files="$(unzip -l "$file" | tail -n1 | awk '{print $2}')"; total="$(unzip -l "$file" | tail -n1 | awk '{print $1}')"
    r2 cp --no-progress "$file" "s3://$R2_BUCKET/$PREFIX/zip/$file" >/dev/null && record "$repo" "$branch" ok "$(stat -c %s "$file")" "$files" "$total"
    rm -f "$file"
done < batch.txt
shutdown -h now

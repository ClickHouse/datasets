#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 600G
# mode: cron
# schedule: 0 3 1 * *
# timeout: 40h
# Checks archive.org for a newer Stack Overflow data dump (published about every 3 months);
# when there is one, downloads the 7z archives, streams the XML to JSON and rebuilds all tables.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws curl jq p7zip python3
create_tables

meta="$(curl -fsSL 'https://archive.org/metadata/stackexchange')"
version="$(jq -r '.files[] | select(.name == "stackoverflow.com-Posts.7z") | .mtime' <<<"$meta")"
[ -n "$version" ] && [ "$version" != null ] || die "could not read the dump metadata from archive.org"
if [ "$(state_get dump_version)" = "$version" ]; then log "dump $version already loaded"; exit 0; fi
log "new dump: mtime $version (have: $(state_get dump_version none))"

cd "$WORK_DIR"
load() { # load <Table> <Xml name> [select expression]
    local t="$1" name="$2" sel="${3:-*}"
    local f="stackoverflow.com-$name.7z"
    fetch "https://archive.org/download/stackexchange/$f" "$f"
    r2_upload "$f" "$(r2_raw_prefix "$(date -u -d "@$version" +%Y-%m-%d)/$f")"
    local s; s="$(create_staging "stackoverflow_$t")"
    log "converting and loading $name"
    7z x -so "$f" | python3 "$DATASET_DIR/update/xml2json.py" \
        | ch --date_time_input_format best_effort --input_format_skip_unknown_fields 1 --input_format_defaults_for_omitted_fields 1 \
             --query "INSERT INTO \`$DB\`.\`$s\` $( [ "$sel" = '*' ] && echo '' || echo "($sel)" ) FORMAT JSONEachRow"
    replace_from_staging "stackoverflow_$t" "$s"
    rm -f "$f"
    log "stackoverflow_$t: $(table_rows "stackoverflow_$t") rows"
}
load posts Posts
load votes Votes
load comments Comments
load users Users
load badges Badges
load postlinks PostLinks
load posthistory PostHistory
state_set dump_version "$version"

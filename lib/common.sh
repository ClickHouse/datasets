#!/usr/bin/env bash
# Shared library for all dataset scripts.
#
# Usage at the top of <dataset>/<populate|update|monitor>/run.sh:
#
#     source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
#     dataset_init            # sets DATASET, ACTION, DATASET_DIR, STATE_DIR; loads config; takes the lock
#
# Every script also carries a metadata header parsed by lib/run.sh and lib/cron.sh:
#
#     # runner: inline | machine        where to run (any machine / the shared EC2 machine)
#     # cpu: 16                         minimum vCPUs      (machine runner only)
#     # memory: 64G                     minimum RAM        (machine runner only)
#     # disk: 500G                      minimum local disk (machine runner only)
#     # mode: once | cron | daemon      how the script runs (update scripts)
#     # schedule: 0 * * * *             cron schedule (mode: cron); daemons are checked every minute
#     # aws-role: worker | fleet        needs AWS permissions (fleet = may launch more EC2 instances)
#     # timeout: 6h                     kill the run after this time (optional)

set -euo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$LIB_DIR/.." && pwd)"

################################################################################
# Logging
################################################################################

log()  { printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${DATASET:-datasets}" "$*" >&2; }
warn() { log "WARNING: $*"; }
die()  { log "ERROR: $*"; exit 1; }

################################################################################
# Configuration
################################################################################

load_config() {
    local f="${DATASETS_CONFIG:-$REPO_ROOT/config.env}"
    if [ -f "$f" ]; then
        # shellcheck disable=SC1090
        set -a; source "$f"; set +a
    fi
    # PIN THE BIGQUERY ACCOUNT. `bq` authenticates through gcloud's *active* account, so a human
    # running `gcloud auth login` on this box silently repoints every loader that reads BigQuery -
    # npm, go, pypi, crux, rum_archive, deps_dev - at their own credentials. On 2026-12-05 that
    # login also dropped the service account from `gcloud auth list` entirely, and six loaders
    # began failing with "Reauthentication failed. cannot prompt during non-interactive
    # execution"; deps_dev restarted seventy times before anyone looked. The key is still on disk,
    # so naming the account per process restores it without touching the active one, and without
    # a human's token expiring inside a day - the reason this is all service accounts, per
    # lib/bigquery-credentials.sh.
    [ -z "${BQ_ACCOUNT:-}" ] || export CLOUDSDK_CORE_ACCOUNT="$BQ_ACCOUNT"
    : "${CLICKHOUSE_HOST:=localhost}"
    : "${CLICKHOUSE_PORT:=9000}"
    : "${CLICKHOUSE_USER:=default}"
    : "${CLICKHOUSE_PASSWORD:=}"
    : "${CLICKHOUSE_SECURE:=0}"
    : "${CLICKHOUSE_DATABASE:=datasets}"
    : "${DATASETS_DB_DISK:=datasets_db}"
    : "${DATASETS_DB_PREFIX:=db/}"
    : "${R2_BUCKET:=clickhouse-datasets}"
    # The bucket is also exposed as an anonymous (unsigned) S3 endpoint; readers use it, no credentials.
    DATASETS_PUBLIC_URL_DEFAULT="https://data.clickhouse.com/public-datasets"
    : "${R2_PUBLIC_URL:=$DATASETS_PUBLIC_URL_DEFAULT}"
    # AWS credentials from an SSO profile, if one is named. The alternative is pasting a key
    # into config.env, and an Identity Center role does not have one to paste: it issues
    # temporary credentials that expire - 2026-11-14T00:04 for the session this was written
    # against - so they have to be fetched per run rather than stored. A re-run after
    # `aws sso login` therefore picks up fresh ones with no edit anywhere.
    #
    # Quiet and forgiving on purpose: this runs in every script, and a missing CLI, an expired
    # token or no profile at all must leave the datasets that need no credentials working.
    if [ -n "${DATASETS_AWS_PROFILE:-}" ] && [ -z "${AWS_ACCESS_KEY_ID:-}" ] \
       && command -v aws >/dev/null 2>&1; then
        eval "$(aws configure export-credentials --profile "$DATASETS_AWS_PROFILE" \
                    --format env 2>/dev/null || true)" || true
    fi
    : "${AWS_REGION:=eu-west-1}"
    : "${DATASETS_MACHINE_NAME:=datasets-worker}"
    : "${DATASETS_MACHINE_USER:=ubuntu}"
    : "${DATASETS_STATE_DIR:=$REPO_ROOT/.state}"
    : "${DATASETS_LOG_DIR:=$REPO_ROOT/logs}"
    if [ -n "${R2_ACCOUNT_ID:-}" ]; then
        R2_ENDPOINT="https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"
        R2_BUCKET_URL="${R2_ENDPOINT}/${R2_BUCKET}"
    else
        R2_ENDPOINT=""
        R2_BUCKET_URL=""
    fi
    export R2_ENDPOINT R2_BUCKET_URL DATASETS_PUBLIC_URL_DEFAULT R2_PUBLIC_URL
    DB="$CLICKHOUSE_DATABASE"
}

# aws_creds_fresh [<seconds>]
# Re-export credentials from DATASETS_AWS_PROFILE if the ones in the environment expire within
# <seconds> (default 900). A long loader exports them once at startup and holds them for
# hours; an Identity Center role issues credentials that last twelve, so the arXiv load - six
# hours of 500 MB tarballs - outlives its own authentication and then spends the remainder
# failing every download in the queue.
#
# Cheap enough to call per unit of work: the CLI reads its own cache and only talks to AWS
# when the cached role session has gone. The useful consequence is that `aws sso login` in
# another terminal is picked up without restarting anything.
#
# Returns non-zero when it cannot get credentials that outlast the margin - which is the
# signal to stop rather than to carry on failing.
aws_creds_fresh() {
    local margin="${1:-900}" now exp
    [ -n "${DATASETS_AWS_PROFILE:-}" ] || return 0
    command -v aws >/dev/null 2>&1 || return 0
    now="$(date -u +%s)"
    exp="$(date -u -d "${AWS_CREDENTIAL_EXPIRATION:-1970-01-01}" +%s 2>/dev/null || echo 0)"
    if [ "$((exp - now))" -ge "$margin" ]; then return 0; fi
    eval "$(aws configure export-credentials --profile "$DATASETS_AWS_PROFILE" --format env 2>/dev/null)" || return 1
    exp="$(date -u -d "${AWS_CREDENTIAL_EXPIRATION:-1970-01-01}" +%s 2>/dev/null || echo 0)"
    [ "$((exp - now))" -ge "$margin" ]
}

################################################################################
# Disks
#
# One plain_rewritable disk per dataset (bucket prefix `data/<dataset>/`) plus one for the published
# database metadata (`db/`). A disk builds its whole path map when it is created - two S3 requests per
# directory, for every table and every part under its prefix - so a reader that attaches one dataset
# must not pay for the rest of the collection, which is what a single shared disk made it do.
#
# The writer addresses each disk by name, from credentials in its configuration. Readers never do: the
# statements in this repository carry the disk inline, anonymous and read-only, so attaching a table or
# the whole database needs no configuration file at all.
################################################################################

# dataset_disk <dataset>            name of the writer's disk for a dataset (its own name)
#   DATASETS_DISK_OVERRIDE=default, with CLICKHOUSE_DATABASE=<scratch db>, runs a loader end to end
#   on the writer before its R2 disk is installed - for testing a new dataset, never for a real load.
dataset_disk() { echo "${DATASETS_DISK_OVERRIDE:-${1:-$DATASET}}"; }
# dataset_prefix <dataset>          bucket prefix holding that dataset's tables
dataset_prefix() { echo "data/${1:-$DATASET}/"; }
# public_disk <prefix>              inline, anonymous, read-only disk function for a bucket prefix
#
# use_adaptive_timeouts = false, because it cannot be tuned, only turned off. With it on, the first two
# attempts of every request get a 200 ms first-byte budget, a compile-time constant in
# ConnectionTimeouts::getAdaptiveTimeouts that the configured timeout can only lower, never raise. The
# bucket is in ENAM and Cloudflare does not cache these objects, so every request reaches North America:
# measured from the bucket's own region the first byte takes 83 ms at the median and 345 ms at the 99th,
# and 6% of requests already miss that budget. A reader in Europe or Asia adds a transcontinental round
# trip to all of those numbers and would miss it most of the time, paying 2 x 200 ms of dead time and
# three requests to R2 for every read. request_timeout_ms keeps a genuinely stuck request bounded, which
# is what the adaptive timeout was doing.
public_disk() {
    printf "disk(type = 's3_plain_rewritable', endpoint = '%s/%s', no_sign_request = true, readonly = true, use_adaptive_timeouts = false, request_timeout_ms = 10000)" \
        "$R2_PUBLIC_URL" "$1"
}
# dataset_public_disk <dataset>     the same for a dataset's tables
dataset_public_disk() { public_disk "$(dataset_prefix "${1:-$DATASET}")"; }
# database_public_disk              the same for the published database metadata
database_public_disk() { public_disk "${DATASETS_DB_PREFIX:-db/}"; }

require_config() {
    local missing=()
    for v in "$@"; do
        [ -n "${!v:-}" ] || missing+=("$v")
    done
    [ ${#missing[@]} -eq 0 ] || die "Missing configuration: ${missing[*]} (see config.env.example)"
}

# Returns the value of a "# key: value" header line of a script.
script_meta() {
    local file="$1" key="$2"
    sed -n -E "s/^# *${key}: *(.*)$/\1/p" "$file" | head -n1 | sed -E 's/[[:space:]]+$//'
}

on_machine() { [ -f /etc/datasets/machine ]; }

################################################################################
# Dataset context, state and locking
################################################################################

# Derives DATASET/ACTION from the calling script path <dataset>/<action>/run.sh
dataset_init() {
    local script="${BASH_SOURCE[1]}"
    SCRIPT_PATH="$(cd "$(dirname "$script")" && pwd)/$(basename "$script")"
    ACTION="$(basename "$(dirname "$SCRIPT_PATH")")"
    DATASET_DIR="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd)"
    DATASET="$(basename "$DATASET_DIR")"
    load_config
    STATE_DIR="$DATASETS_STATE_DIR/$DATASET"
    WORK_DIR="$STATE_DIR/$ACTION"
    mkdir -p "$WORK_DIR" "$DATASETS_LOG_DIR"
    export DATASET ACTION DATASET_DIR STATE_DIR WORK_DIR SCRIPT_PATH
    if [ "${DATASETS_NO_LOCK:-0}" != 1 ]; then
        # populate and update of one dataset write the same tables out of the same working directory, so
        # they share a lock - otherwise cron can start an update on top of a running backfill, and for a
        # dataset like clickhouse_git that means two git checkouts in one clone. monitor only reads.
        # An action that writes a different table from a different source does not contend
        # with the backfill, and must not wait nine days behind it: wikistat/pagecounts loads
        # wikistat_pagecounts_old off dumps.wikimedia.org while wikistat/populate is still
        # working through pageviews off the S3 mirror. Its own lock, so two of *it* still
        # cannot overlap.
        # fourplebs/images loads a different table from a different source - thirty-two
        # terabytes of tarballs that take days - and must not sit behind the text reload, nor
        # hold it up. Its own lock, so two of *it* still cannot overlap.
        case "$ACTION" in
            monitor)     acquire_lock monitor ;;
            pagecounts)  acquire_lock pagecounts ;;
            images)      acquire_lock images ;;
            # phenocam/daac loads the 2000-2023 backlog from NASA's copy while update keeps
            # loading from PhenoCam; they split the site-months between them (phenocam/lib.sh).
            daac)        acquire_lock daac ;;
            # payer_prices/rates loads the insurers' rate files - hours to days - while the daily
            # update collects their indexes, which must not wait: Anthem keeps only the current
            # month online. Different tables, its own lock.
            rates)       acquire_lock rates ;;
            # gaia/dr4 loads the DR4 release - 82 TB over days - into dr4_* tables while
            # gaia/populate finishes DR3's gaia_source. Different tables, its own lock.
            dr4)         acquire_lock dr4 ;;
            # github_events/purge deletes the rows a deletion request covers. The update daemon
            # holds `write` for as long as it runs - that is, always - and the purge is one
            # mutation that cannot conflict with its inserts, which filter the same rows out.
            purge)       acquire_lock purge ;;
            # github_events/dedup is the same kind of one-off mutation; sharing purge's lock keeps
            # the two from ever running at once.
            dedup)       acquire_lock purge ;;
            # github_events/history loads GH Archive's past (2011 to 2026-08) month by month,
            # for days, beside the update daemon that holds `write` for ever. They split the
            # timeline at GHE_HOURLY_FROM / GHE_HISTORY_UNTIL, so neither writes the other's hours.
            history)     acquire_lock history ;;
            # hackernews/play adds the history play.clickhouse.com kept beside the update daemon, which
            # holds `write` for ever. It only inserts, and its rows are older than the daemon's.
            play)        acquire_lock play ;;
            # clickhouse_git/prs diffs pull requests every minute into tables of their own, from a
            # clone of its own, and must not wait out the daily git-import behind `write`.
            prs)         acquire_lock prs ;;
            # oeis/bfiles crawls b-files at one request per ten seconds, for hours when there is a
            # backlog, into tables the daily reload of the entries does not touch.
            bfiles)      acquire_lock bfiles ;;
            *)           acquire_lock write ;;
        esac
    else
        # A worker started by a script that already holds the lock inherits the open descriptor, and
        # flock follows the descriptor rather than the process: kill the parent and the lock stays
        # held for as long as any child - or any tool a child spawned - is still running. That is how
        # a cron job comes to report "another instance is running" with nothing left to run. A worker
        # asked not to lock has no business holding one, so it lets go of the inherited one.
        # Only when it is actually open: `exec 9>&-` on a descriptor that was never opened is a
        # redirection error on a special builtin, and that ends the shell whatever follows it.
        [ ! -e /proc/self/fd/9 ] || exec 9>&-
    fi
    trap 'rc=$?; [ $rc -eq 0 ] || log "exited with code $rc"' EXIT
}

# Exclusive non-blocking lock; exits 0 quietly if another instance is running
# (cron may start the same script again while the previous run is still going).
acquire_lock() {
    local name="$1"
    mkdir -p "$STATE_DIR"
    exec 9>"$STATE_DIR/$name.lock"
    if ! flock -n 9; then
        log "another instance of $DATASET/$name is running; exiting"
        exit 0
    fi
}

state_get() { local f="$STATE_DIR/$1"; [ -f "$f" ] && cat "$f" || echo "${2:-}"; }
state_set() { mkdir -p "$STATE_DIR"; printf '%s\n' "$2" > "$STATE_DIR/$1.tmp" && mv "$STATE_DIR/$1.tmp" "$STATE_DIR/$1"; }

################################################################################
# Prerequisites (assume a fresh Ubuntu machine)
################################################################################

SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then SUDO="sudo -n"; fi

apt_install() {
    local pkgs=("$@")
    log "installing apt packages: ${pkgs[*]}"
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get update -qq >/dev/null
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${pkgs[@]}" >/dev/null
}

install_clickhouse() {
    if command -v clickhouse >/dev/null 2>&1; then return; fi
    log "installing clickhouse binary"
    local tmp; tmp="$(mktemp -d)"
    (cd "$tmp" && curl -fsSL https://clickhouse.com/ | sh >/dev/null)
    $SUDO install -m 0755 "$tmp/clickhouse" /usr/local/bin/clickhouse
    for alias in clickhouse-client clickhouse-local clickhouse-server clickhouse-git-import; do
        [ -e "/usr/local/bin/$alias" ] || $SUDO ln -s clickhouse "/usr/local/bin/$alias"
    done
    rm -rf "$tmp"
}

install_awscli() {
    if command -v aws >/dev/null 2>&1; then return; fi
    log "installing AWS CLI v2"
    apt_install unzip curl
    local tmp; tmp="$(mktemp -d)"
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o "$tmp/awscliv2.zip"
    (cd "$tmp" && unzip -q awscliv2.zip && $SUDO ./aws/install >/dev/null)
    rm -rf "$tmp"
}

install_github_release_binary() {
    # install_github_release_binary <command> <url>
    local cmd="$1" url="$2"
    if command -v "$cmd" >/dev/null 2>&1; then return; fi
    log "installing $cmd from $url"
    local tmp; tmp="$(mktemp -d)"
    curl -fsSL "$url" -o "$tmp/download"
    case "$url" in
        *.tar.gz|*.tgz) tar -xzf "$tmp/download" -C "$tmp"; local bin; bin="$(find "$tmp" -type f -name "$cmd" | head -n1)"; $SUDO install -m 0755 "$bin" "/usr/local/bin/$cmd" ;;
        *.zip) (cd "$tmp" && unzip -q download); local bin; bin="$(find "$tmp" -type f -name "$cmd" | head -n1)"; $SUDO install -m 0755 "$bin" "/usr/local/bin/$cmd" ;;
        *) $SUDO install -m 0755 "$tmp/download" "/usr/local/bin/$cmd" ;;
    esac
    rm -rf "$tmp"
}

# ensure_prereqs <tool>...  Installs what is missing. Known tools:
#   clickhouse aws jq curl wget unzip xz zstd parallel aria2 git python3 pip websocat scc p7zip pigz s5cmd rclone
ensure_prereqs() {
    local apt_pkgs=()
    for tool in "$@"; do
        case "$tool" in
            clickhouse) install_clickhouse ;;
            aws) install_awscli ;;
            jq)       command -v jq       >/dev/null || apt_pkgs+=(jq) ;;
            curl)     command -v curl     >/dev/null || apt_pkgs+=(curl) ;;
            wget)     command -v wget     >/dev/null || apt_pkgs+=(wget) ;;
            unzip)    command -v unzip    >/dev/null || apt_pkgs+=(unzip) ;;
            xz)       command -v xz       >/dev/null || apt_pkgs+=(xz-utils) ;;
            zstd)     command -v zstd     >/dev/null || apt_pkgs+=(zstd) ;;
            # 7.15 in Ubuntu still reads the level 1 archives the Internet Census 2012 was packed with.
            zpaq)     command -v zpaq     >/dev/null || apt_pkgs+=(zpaq) ;;
            rsync)    command -v rsync    >/dev/null || apt_pkgs+=(rsync) ;;
            parallel) command -v parallel >/dev/null || apt_pkgs+=(parallel) ;;
            # Many connections to one file. Needed where a single stream is slow and the
            # object is huge - the Internet Archive serves one tarball at 3 MB/s and eight
            # at 100 MB/s, which for a 408 GB tarball is the difference between days and an hour.
            aria2)    command -v aria2c   >/dev/null || apt_pkgs+=(aria2) ;;
            git)      command -v git      >/dev/null || apt_pkgs+=(git) ;;
            python3)  command -v python3  >/dev/null || apt_pkgs+=(python3) ;;
            pip)      command -v pip3     >/dev/null || apt_pkgs+=(python3-pip) ;;
            p7zip)    command -v 7z       >/dev/null || apt_pkgs+=(p7zip-full) ;;
            pigz)     command -v pigz     >/dev/null || apt_pkgs+=(pigz) ;;
            gzip)     command -v gzip     >/dev/null || apt_pkgs+=(gzip) ;;
            bzip2)    command -v bzip2    >/dev/null || apt_pkgs+=(bzip2) ;;
            lbzip2)   command -v lbzip2   >/dev/null || apt_pkgs+=(lbzip2) ;;
            tar)      command -v tar      >/dev/null || apt_pkgs+=(tar) ;;
            # squashfs-tools, for an archive distributed as a filesystem image rather
            # than an archive format - the UTZOO Usenet tapes are a 1.65 GB squashfs.
            unsquashfs) command -v unsquashfs >/dev/null || apt_pkgs+=(squashfs-tools) ;;
            make)     command -v make     >/dev/null || apt_pkgs+=(build-essential) ;;
            gcc)      command -v gcc      >/dev/null || apt_pkgs+=(build-essential) ;;
            rclone)   command -v rclone   >/dev/null || apt_pkgs+=(rclone) ;;
            # R, for a dataset whose source is a generator written in R rather than a file.
            # r-cran-data.table rather than install.packages: the distribution package is built
            # against the distribution's OpenMP and needs no compiler on the machine.
            R)          command -v Rscript >/dev/null || apt_pkgs+=(r-base-core) ;;
            # nauty, for graph generation and isomorphism. Debian prefixes every tool with
            # nauty- to keep names like `geng` and `labelg` out of /usr/bin.
            nauty)      command -v nauty-geng >/dev/null || apt_pkgs+=(nauty) ;;
            data.table) Rscript -e 'library(data.table)' >/dev/null 2>&1 || apt_pkgs+=(r-base-core r-cran-data.table) ;;
            # v1.14.1, not v1.14.0: the 1.14.0 release has no websocat.aarch64-unknown-linux-musl asset
            # (only websocat_max), so this 404s on arm64 and every websocat user - bluesky - cannot run.
            websocat) install_github_release_binary websocat "https://github.com/vi/websocat/releases/download/v1.14.1/websocat.$(uname -m)-unknown-linux-musl" ;;
            scc)      install_github_release_binary scc "https://github.com/boyter/scc/releases/download/v3.5.0/scc_Linux_$(uname -m | sed 's/aarch64/arm64/').tar.gz" ;;
            s5cmd)    install_github_release_binary s5cmd "https://github.com/peak/s5cmd/releases/download/v2.3.0/s5cmd_2.3.0_Linux-$(uname -m | sed 's/x86_64/64bit/; s/aarch64/arm64/').tar.gz" ;;
            *) die "ensure_prereqs: unknown tool '$tool'" ;;
        esac
    done
    if [ ${#apt_pkgs[@]} -gt 0 ]; then apt_install "${apt_pkgs[@]}"; fi
}

# pip_install <package>...   (system-wide, tolerant of PEP 668)
pip_install() {
    ensure_prereqs python3 pip
    for p in "$@"; do
        python3 -c "import $(echo "$p" | sed 's/[-=<>].*//; s/-/_/g')" 2>/dev/null && continue
        log "pip installing $p"
        pip3 install -q --break-system-packages "$p" 2>/dev/null || pip3 install -q "$p"
    done
}

################################################################################
# ClickHouse client wrappers (talk to the writer server)
################################################################################

ch_client_args() {
    # Long timeouts: DDL on object storage (REPLACE/DROP of big tables) can take many minutes.
    local args=(--host "$CLICKHOUSE_HOST" --port "$CLICKHOUSE_PORT" --user "$CLICKHOUSE_USER" --receive_timeout 86400 --send_timeout 86400)
    [ -z "$CLICKHOUSE_PASSWORD" ] || args+=(--password "$CLICKHOUSE_PASSWORD")
    [ "$CLICKHOUSE_SECURE" = 1 ] && args+=(--secure)
    printf '%s\n' "${args[@]}"
}

# ch [client options] --query "..."    (all output to stdout)
ch() {
    local args; mapfile -t args < <(ch_client_args)
    clickhouse client "${args[@]}" "$@"
}

# ch_query "SQL" [client options]   (stdin closed: an inline INSERT ... VALUES must not wait for more data)
ch_query() {
    local q="$1"; shift || true
    ch "$@" --query "$q" </dev/null
}

# ch_multi < file.sql   (multiple statements)
ch_multi() { ch --multiquery "$@"; }

# Connection string for remoteSecure()/remote() usage inside clickhouse-local queries.
ch_remote_function() {
    # ch_remote_function <table>  ->  remote('host:port', 'db.table', 'user', 'password')
    local table="$1"
    if [ "$CLICKHOUSE_SECURE" = 1 ]; then
        printf "remoteSecure('%s:%s', '%s.%s', '%s', '%s')" "$CLICKHOUSE_HOST" "$CLICKHOUSE_PORT" "$DB" "$table" "$CLICKHOUSE_USER" "$CLICKHOUSE_PASSWORD"
    else
        printf "remote('%s:%s', '%s.%s', '%s', '%s')" "$CLICKHOUSE_HOST" "$CLICKHOUSE_PORT" "$DB" "$table" "$CLICKHOUSE_USER" "$CLICKHOUSE_PASSWORD"
    fi
}

table_exists() { [ "$(ch_query "EXISTS TABLE \`$DB\`.\`$1\`")" = 1 ]; }
table_rows()   { ch_query "SELECT count() FROM \`$DB\`.\`$1\`"; }

# Runs the table definition file(s) of the current dataset on the writer.
# The files are ATTACH TABLE statements (with UUIDs), executed as ATTACH TABLE IF NOT EXISTS: on the writer's
# writable disk this creates the table (an empty data directory under its UUID), exactly like a reader attaches
# it. ATTACH does not evaluate DEFAULT expressions, so a default may reference a dictionary that reads from the
# table itself (hackernews.root_id). Dictionaries are created with CREATE DICTIONARY IF NOT EXISTS (lazy load).
# A CLICKHOUSE dictionary source authenticates even when the table it reads is on this very
# server: there is no spelling that means "use the session I was created from". So on a writer
# whose `default` user has a password, a source that names no user tries `default` with an empty
# one and the dictionary never loads - `status = FAILED`, and every later ALTER on a table whose
# DEFAULT calls dictGet fails with it. hackernews was in that state.
#
# The fix cannot go in the .sql, because that same text is what a reader attaches, and on their
# server `default` has no password and works. So the writer injects a user of its own here, and
# the published definition stays credential-free. The user holds no secret either: it cannot
# connect from anywhere but this machine and can only read the dataset database.
DICT_USER="${DATASETS_DICT_USER:-dict_local}"

ensure_dict_user() {
    ch_query "CREATE USER IF NOT EXISTS \`$DICT_USER\` IDENTIFIED WITH no_password HOST LOCAL" >/dev/null
    ch_query "GRANT SELECT ON \`$DB\`.* TO \`$DICT_USER\`" >/dev/null
}

create_table() {
    local f="$1"
    [ -f "$f" ] || f="$DATASET_DIR/$1.sql"
    [ -f "$f" ] || die "table definition not found: $1"
    local dict_user=()
    if grep -q 'SOURCE(CLICKHOUSE(' "$f" && ! grep -qE "SOURCE\(CLICKHOUSE\([^)]*\bUSER " "$f"; then
        ensure_dict_user
        dict_user=(-e "s/SOURCE\(CLICKHOUSE\(/SOURCE(CLICKHOUSE(USER '$DICT_USER' /")
    fi
    sed -E \
        -e 's/^ATTACH TABLE /ATTACH TABLE IF NOT EXISTS /' \
        -e 's/^ATTACH DICTIONARY /CREATE DICTIONARY IF NOT EXISTS /' \
        -e "s/^((ATTACH TABLE|CREATE DICTIONARY) IF NOT EXISTS )datasets\./\1\`$DB\`./" \
        -e "s/'datasets\.([a-z0-9_]+)'/'$DB.\1'/g" \
        -e "s/DB 'datasets'/DB '$DB'/" \
        -e "s/disk = 'datasets'/disk = '$(dataset_disk)'/" \
        "${dict_user[@]}" \
        "$f" | ch_multi
}

create_tables() {
    local f
    # Order: plain tables, then dictionaries (their sources exist now), then tables whose defaults use dictGet.
    for f in $(grep -L -E '^ATTACH DICTIONARY|dictGet' "$DATASET_DIR"/*.sql 2>/dev/null) \
             $(grep -l '^ATTACH DICTIONARY' "$DATASET_DIR"/*.sql 2>/dev/null) \
             $(grep -L '^ATTACH DICTIONARY' "$DATASET_DIR"/*.sql 2>/dev/null | xargs grep -l 'dictGet' 2>/dev/null); do
        [ -e "$f" ] || continue
        log "creating $(basename "$f" .sql) if not exists"
        create_table "$f"
    done
}

# compact_staging <staging>
# Merges the staging table into as few parts as possible before a swap. Moving or replacing a
# partition on this disk copies every file of every part with one CopyObject each (~0.3 s against
# R2), so a swap costs roughly (parts x files per part) x 0.3 s no matter how much data there is:
# 22 M rows in 21 parts of a 22-column table took 11 minutes, the same data in one part takes well
# under one. A merge reads and writes the data once but does it in parallel, so it is far cheaper.
compact_staging() {
    local s="$1" parts
    # Merges first, because this function stops them at the end and is called more than once: a
    # loader may compact to check what it staged, and append_from_staging compacts again before
    # the move. OPTIMIZE against a table whose merges are stopped does not wait and does not
    # no-op - it fails with "Cancelled merging parts" (code 236), which killed three CrUX months
    # on 2026-10-18 after they had staged thirteen million rows each. Starting them first makes
    # the function idempotent; if they were already running this is a no-op.
    ch_query "SYSTEM START MERGES \`$DB\`.\`$s\`" >/dev/null 2>&1 || true
    parts="$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$s' AND active")"
    # FEW ENOUGH IS ENOUGH. This used to compact to exactly one part whatever the size, and the
    # point of compacting is only to make the MOVE PARTITION that follows cheap - that copies an
    # object per file per part against R2, and tpch_sf100's lineitem measured the difference as
    # 506 parts costing over an hour. Perhaps seven seconds a part, so a couple of dozen parts
    # cost a couple of minutes and merging them costs far more than that: npm staged 34.58
    # billion rows in 18 parts and OPTIMIZE FINAL on it was running at a hundredth of its work in
    # five minutes, some eight hours to save two. go's staging will be nearer a hundred billion.
    # Above the threshold the old behaviour is unchanged, because hundreds of parts really do
    # make the swap unbearable.
    if [ "${parts:-0}" -le "${COMPACT_STAGING_MAX_PARTS:-32}" ]; then
        [ "${parts:-0}" -le 1 ] || log "$s: $parts part(s), few enough to move without compacting"
        ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s\`" >/dev/null 2>&1 || true
        return 0
    fi
    log "compacting $s ($parts parts) before the swap"
    # Checked afterwards, not assumed to have worked. OPTIMIZE returns success having done
    # little or nothing, and the cost of believing it falls on the MOVE PARTITION that follows:
    # that copies one object per file per part against R2, so the difference between one part
    # and five hundred is the difference between a minute and an hour.
    #
    # Measured on tpch_sf100's lineitem staging, 2026-11-16: 506 parts in, 472 parts out, with
    # eleven merges consuming thirty-four parts between them, and OPTIMIZE exiting zero. The
    # swap then spent over an hour. It was not the pool being full - seven tasks of sixty-four
    # at the time, and the merge size limit only drops below eight free entries. The reason is
    # still unestablished, which is why `optimize_throw_if_noop` is on: next time it happens
    # the server says why instead of returning success.
    local before="$parts" tries=0 why
    while :; do
        why="$(ch_query "OPTIMIZE TABLE \`$DB\`.\`$s\` FINAL SETTINGS optimize_throw_if_noop = 1" 2>&1)" || true
        parts="$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$s' AND active")"
        [ "${parts:-0}" -gt 1 ] || break
        tries=$((tries + 1))
        if [ "$tries" -ge "${COMPACT_STAGING_TRIES:-10}" ]; then
            warn "$s: $parts parts after $tries attempts to compact (started at $before); the swap will be slow. Last OPTIMIZE said: $(tr '\n' ' ' <<<"$why" | cut -c1-200)"
            break
        fi
        [ "$tries" -ne 1 ] || log "$s: $parts parts after OPTIMIZE, waiting for the merges to catch up"
        sleep 60
    done
    # Then keep it still. A background merge starting on the staging table after the compaction makes
    # the MOVE PARTITION that follows wait for it and time out ("Timeout while waiting for already
    # running merges"); nothing is going to read this table again, so it does not need merging.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s\`"
}

# Every MOVE PARTITION below lifts max_parts_to_move (default 1000) to a million. A staging table
# with packed parts holds many small ones by design - debian_binary's bullseye staged 1,106 - and
# the move is meant to take the whole partition in one statement, not fail on the count.
# Not 0: the setting's description says "zero means unlimited", but on 26.12 a move then fails with
# "Cannot move 1005 parts at once, the limit is 0".
#
# append_from_staging <table> [<staging>]
# Atomically appends everything in the staging table to <table>, then drops the staging table. This
# is how a chunked load (a month of files, a day of traces) becomes all-or-nothing: the long, flaky
# part of the work writes into a table of its own, where a failure is undone by dropping it, and
# only a complete unit is moved into the table readers see.
#
# The partition ids come from system.parts rather than being assumed to be 'all'. An unpartitioned
# table has exactly one, 'all', which is the case everything here uses; a table that still has a
# partition key - during a migration, say - has one per partition, and each moves in turn. Reading
# the list costs nothing and makes the helper correct either way.
#
# Not free: MOVE PARTITION TO TABLE clones every file of every part (see replace_from_staging), so
# compact_staging merges the staging table into one part first and the cost becomes one part's
# worth of CopyObject calls rather than every part's.
#
# Every step is checked rather than left to set -e, because set -e does nothing inside a function
# called from an `if` or `||` - and wikistat/pagecounts calls the whole month that way. There a
# failed MOVE fell through to the DROP, deleting the month's rows while its ledger said loaded.
# A failure now returns 1 and leaves the staging table, so nothing is lost and the caller decides.
append_from_staging() {
    local t="$1" s="${2:-$1_staging}" p parts
    compact_staging "$s" || return 1
    parts="$(ch_query "SELECT DISTINCT partition_id FROM system.parts
                       WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1")" || return 1
    for p in $parts; do
        ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`
                  SETTINGS max_parts_to_move = 1000000" || return 1
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
}

# create_staging <table> [<name>] -> creates an empty table with the same structure, prints its name
#
# The default name is <table>_staging, which is fine for a loader that does one unit at a time and
# wrong for one that runs several in parallel: three workers sharing a staging table drop each
# other's half-finished inserts. Pass a name that includes the unit when the loader is concurrent.
# Dropping a table or a partition is refused above max_[table|partition]_size_to_drop, fifty
# gigabytes by default. That guard is there to stop somebody deleting a terabyte by accident;
# here the drops are halves of swaps that have already built their replacement, and every table
# in this collection over fifty gigabytes would otherwise be unswappable. It cost the
# rum_archive repair two hours of work at the last step, twice:
#
#   Code: 359. Table or Partition in datasets.rum_archive_resources was not dropped.
#   Reason: 1. Size (1.17 TB) is greater than max_[table/partition]_size_to_drop (50.00 GB)
#
# Settings on the statements, not in the server config, so the exemption is exactly here.
DROP_LIMITS="SETTINGS max_table_size_to_drop = 0, max_partition_size_to_drop = 0"

create_staging() {
    local t="$1" s="${2:-$1_staging}"
    # The same drop-size exemption as the swap below: a staging table left behind by an
    # interrupted run is as big as the table it was built for, and without this the next run
    # cannot clear it - which is how the rum_archive repair failed twice rather than once.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
    ch_query "CREATE TABLE \`$DB\`.\`$s\` AS \`$DB\`.\`$t\`"
    echo "$s"
}

# replace_from_staging <table> [<staging>] [copy|move]
# Atomically replaces the contents of <table> with the contents of the staging table (tables have no
# partition key, so this is one REPLACE PARTITION ID 'all'), keeping the UUID of <table> stable.
# Works on plain_rewritable disks (no mutations needed).
#   copy (default): REPLACE PARTITION - atomic per partition, but it clones every object of every
#                   source part, one CopyObject at a time (a few per second against R2), so a table
#                   of a few hundred parts takes hours. A partition the target does not have yet is
#                   moved instead, which is atomic but, see below, not free.
#   move:           DROP + MOVE PARTITION TO TABLE, with a short window in which the partition is
#                   missing; use for very large tables.
#
# MOVE PARTITION TO TABLE copies too. It was described here as a rename on plain_rewritable and it
# is not: measured 2026-10-11 moving snowset_queries_staging into snowset_queries, 3,540
# CopyObject calls at 2.1/s, 28 minutes for 69 million rows. A rename is what plain_rewritable does
# for a part moving *within* a table; across tables ClickHouse clones the part, and a clone on
# object storage is a per-file server-side copy.
#
# The cost is per file, not per byte, so it scales with the width of the table rather than its
# size. That used to be invisible because every part was Compact - one object for all columns,
# about six files a part. Since min_bytes_for_wide_part went back to the default, a 93-column part
# is about 196 files, so the same swap is thirty times the requests. For a dataset loaded once this
# is minutes; for a wide table reloaded on a cron it is the dominant cost of the reload, and the
# way out is to append rather than replace, not to go back to Compact parts.
replace_from_staging() {
    local t="$1" s="${2:-$1_staging}" mode="${3:-${REPLACE_MODE:-copy}}" p
    local new old
    compact_staging "$s"
    new="$(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1")"
    old="$(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$t' AND active ORDER BY 1")"
    for p in $new; do
        if grep -qx "$p" <<<"$old"; then
            if [ "$mode" = move ]; then
                ch_query "ALTER TABLE \`$DB\`.\`$t\` DROP PARTITION ID '$p' $DROP_LIMITS"
                ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`
                  SETTINGS max_parts_to_move = 1000000"
            else
                ch_query "ALTER TABLE \`$DB\`.\`$t\` REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$s\` $DROP_LIMITS"
            fi
        else
            ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`
                  SETTINGS max_parts_to_move = 1000000"
        fi
    done
    for p in $old; do
        grep -qx "$p" <<<"$new" || ch_query "ALTER TABLE \`$DB\`.\`$t\` DROP PARTITION ID '$p' $DROP_LIMITS"
    done
    # Asynchronous drop: removing the objects of a big table can take a long time.
    # With the size exemption: in copy mode REPLACE PARTITION leaves the staging table as full as
    # the table it was copied into, and a staging table over 50 GB is otherwise refused (code 359)
    # after the swap has happened - which is how debian_binary's weekly update of 2026-12-03 died
    # with debian_binary_files replaced and debian_binary_packages not, 212 GB of staging left.
    ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
}

# replace_partitions_from_staging <table> <staging>
# Puts the staging table's partitions live and touches no other partition of <table>: each one the
# target has is REPLACEd, each one it lacks is MOVEd in. For tables loaded a partition at a time -
# debian_binary's and debian's per-release tables, PARTITION BY release - where
# replace_from_staging would drop every release the staging table does not hold.
replace_partitions_from_staging() {
    local t="$1" s="$2" p old
    compact_staging "$s"
    old="$(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$t' AND active")"
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$s' AND active"); do
        if grep -qx "$p" <<<"$old"; then
            ch_query "ALTER TABLE \`$DB\`.\`$t\` REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$s\` $DROP_LIMITS"
        else
            ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`
                  SETTINGS max_parts_to_move = 1000000"
        fi
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
}

# resume_staging <table> <keys file: key<TAB>version per line>
#
# Returns the name of the staging table to use, keeping an existing one when it can be trusted.
#
# `create_staging` drops first, which is right for a load that takes minutes and wrong for one
# that takes hours: the resume logic in a long loader can never fire, because the table it asks
# "what have I already got?" was dropped two lines earlier. Debian is 43,892 source packages and
# a failure 800 in should not cost those 800.
#
# Trusted means: every (key, version) in the staging table is one the current index still
# asks for. If the index has moved on - a new upload, a removal - the half-built table is mixing
# two vintages and is thrown away rather than finished. Checked on the distinct pairs, not on
# every row, so it costs a scan of one small column.
resume_staging() {
    local t="$1" keys="$2" s="${3:-$1_staging}" stale k="${3:-$1_staging}_keys" kc indexed
    if table_exists "$s"; then
        # THE KEY COLUMN IS NOT ALWAYS CALLED `package`. Only cran and debian call it that; cpan
        # calls it `distribution` and the other six corpora call it `name`. Hardcoding `package`
        # made the staleness query below fail with UNKNOWN_IDENTIFIER on seven of the nine
        # datasets - and because an empty result was read as "stale", a resumed run then DROPPED
        # the staging table it was supposed to be protecting. npm lost 16.01 billion rows and 48
        # hours of fetching to this on 2026-11-26; they came back only because the drop was eight
        # minutes old and UNDROP still had them. Ask the table what its key is called.
        kc="$(ch_query "SELECT name FROM system.columns
                        WHERE database = '$DB' AND table = '$s' AND position = 1")" \
            || die "$s: could not read the name of its key column"
        [ -n "$kc" ] || die "$s: could not read the name of its key column"
        # The keys go into a table of their own rather than through `input()`, which only exists
        # inside INSERT - a SELECT that uses it fails, and the empty result read as "stale" threw
        # away a staging table that was perfectly good.
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$k\`"
        ch_query "CREATE TABLE \`$DB\`.\`$k\` (\`$kc\` String, version String)
                  ENGINE = MergeTree ORDER BY \`$kc\` SETTINGS disk = '$(dataset_disk)'"
        ch_insert_file "$k" "$keys" TabSeparated
        # A FAILED QUERY IS NOT AN ANSWER. `stale` comes back empty both when nothing is stale and
        # when the query could not run at all, and reading the second as the first destroys the
        # very thing this function exists to preserve. Days of work are on the other side of this
        # branch, so anything short of a number means stop, not drop.
        stale="$(ch_query "
            SELECT count() FROM (SELECT DISTINCT \`$kc\`, version FROM \`$DB\`.\`$s\`) AS s
            LEFT ANTI JOIN \`$DB\`.\`$k\` AS m USING (\`$kc\`, version)")" \
            || die "$s: could not tell whether it is stale; refusing to drop it"
        [ -n "$stale" ] || die "$s: the staleness check returned nothing; refusing to drop it"
        if [ "$stale" = 0 ]; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$k\`"
            echo "$s"
            return 0
        fi
        # STALE PAIRS ARE NOT WORTH A RESTART. This used to throw the staging table away the
        # moment one pair did not match, and on 2026-11-28 that cost npm 22 billion staged rows
        # and two days of fetching because FIVE packages of 4,631,914 had moved - the deps.dev
        # export is not quite reproducible even at a fixed snapshot.
        #
        # These corpora are allowed to drift (the user's call, 2026-11-28: "we can accept some
        # quality drift"). A week of npm churn is a few per cent of the index, so a line drawn
        # anywhere near it turns an ordinary snapshot rollover into a restart of a five-day
        # load. The rows the index has dropped are removed and the rest is kept; the wholesale
        # drop is left for the case it was written for, a staging table that is simply not of
        # this corpus at all.
        indexed="$(grep -c . "$keys" || true)"
        if [ "${indexed:-0}" -gt 0 ] && python3 -I -c "
import sys
sys.exit(0 if int(sys.argv[1]) <= float(sys.argv[3]) * int(sys.argv[2]) else 1)
" "$stale" "$indexed" "${STAGING_MAX_STALE_SHARE:-0.25}"; then
            warn "$s holds $stale of $indexed package(s) the current index no longer lists; dropping those rows and keeping the rest"
            # Synchronously, so the re-fetch cannot overlap the removal; see lib/cloud-import.sh.
            ch_query "ALTER TABLE \`$DB\`.\`$s\` DELETE WHERE (\`$kc\`, version) IN (
                          SELECT \`$kc\`, version
                          FROM (SELECT DISTINCT \`$kc\`, version FROM \`$DB\`.\`$s\`) AS d
                          LEFT ANTI JOIN \`$DB\`.\`$k\` AS m USING (\`$kc\`, version))
                      SETTINGS mutations_sync = 2" \
                || die "$s: could not remove the rows the index no longer lists"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$k\`"
            echo "$s"
            return 0
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$k\`"
        warn "$s holds $stale of $indexed package(s) the current index no longer lists; starting it fresh"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
    fi
    create_staging "$t" "$s"
}

# pin_snapshot <pin file> <staging table> <the latest snapshot>
#
# Holds a weekly index still for as long as a load is using it, and prints the one to use.
#
# deps.dev publishes a new snapshot every Monday, and the index is also the resume key: a run
# picks up where it left off by asking which of the index's (key, version) pairs it has already
# staged, and resume_staging throws the staging table away when it holds pairs the index no
# longer lists. So on the morning a new snapshot appears, a load in progress does not continue
# against the new index - it starts again from nothing.
#
# npm needs about five days and go about ten. Against a seven-day index neither can ever finish:
# go would be reset every Monday for as long as it ran. Pinning costs the load being a few days
# behind the registry at the moment it lands, which the next scheduled run corrects, and that is
# the cheaper of the two.
#
# The pin lives and dies with the staging table, so a load that has finished - or one that has
# not started - always takes the newest snapshot.
pin_snapshot() {
    local f="$1" staging="$2" latest="$3" pinned
    if [ -s "$f" ] && table_exists "$staging"; then
        pinned="$(cat "$f")"
        if [ -n "$pinned" ]; then
            [ "$pinned" = "$latest" ] \
                || warn "deps.dev has moved on to $latest; staying on $pinned until the load in progress finishes"
            printf '%s' "$pinned"
            return 0
        fi
    fi
    mkdir -p "$(dirname "$f")"
    printf '%s' "$latest" > "$f"
    printf '%s' "$latest"
}

# stage_have <lines staging> <files staging> <have file>
#
# Writes the keys already staged, for a resumed run's "what have I got?" filter - and first
# removes the rows that would make that filter lie.
#
# A chunk is written in two statements, lines and then files, and `have` is read from the files
# table. A run killed between the two therefore leaves a package whose lines are staged and whose
# files are not: the resume does not find it in `have`, fetches it again, and inserts its lines a
# SECOND time. Nothing downstream notices, because the only completeness check is against the
# index, and the index says nothing about how many lines a package ought to have. go was carrying
# 353 such modules after a SIGTERM on 2026-11-26.
#
# Writing files first would be worse, not better: a package would then be marked done with no
# lines at all, and silent loss is harder to find than noisy duplication. So the order stays, and
# the orphans are cleared here, before anything reads `have`.
stage_have() {
    local sl="$1" sf="$2" have="$3" kc orphans
    : > "$have"
    table_exists "$sf" || return 0
    kc="$(ch_query "SELECT name FROM system.columns
                    WHERE database = '$DB' AND table = '$sf' AND position = 1")" \
        || die "$sf: could not read the name of its key column"
    [ -n "$kc" ] || die "$sf: could not read the name of its key column"
    orphans="$(ch_query "
        SELECT count() FROM (SELECT DISTINCT \`$kc\` FROM \`$DB\`.\`$sl\`) AS l
        LEFT ANTI JOIN (SELECT DISTINCT \`$kc\` FROM \`$DB\`.\`$sf\`) AS f USING (\`$kc\`)")" \
        || die "$sl: could not look for half-staged rows"
    if [ "${orphans:-0}" != 0 ]; then
        warn "$sl: $orphans key(s) staged without their file rows by an interrupted run; clearing them"
        # A MUTATION IS NOT SCHEDULED AT ALL unless the merge pool has at least
        # number_of_free_entries_in_pool_to_execute_mutation free slots - 20 of 64 by default -
        # and this writer routinely has fewer, because clickpy, minicrawl and the rest keep it
        # busy. go's orphan clearing sat at parts_to_do = 8 for twenty-four hours with a ten-day
        # load stopped behind it, and nothing in the logs said why: the mutation is not failing,
        # not postponed with a reason, simply never picked up. The guard is there to keep threads
        # for regular merges, which is right for a mutation that rewrites parts and wrong for a
        # mask write that finishes in seconds. Lowered for this staging table only - it is
        # transient and dropped at the swap, so nothing outlives the change.
        ch_query "ALTER TABLE \`$DB\`.\`$sl\` MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = 2" \
            || warn "$sl: could not lower the mutation scheduling threshold; the clear may wait for a quiet pool"
        # LIGHTWEIGHT, and this is a reversal of what the first version of this did. The
        # heavyweight ALTER ... DELETE was chosen so that no `_row_exists` column could travel
        # into the published table when replace_from_staging moves the parts. That cost was
        # badly misjudged: it rewrites every part holding a matching row, so removing 1,752
        # modules from go's staging meant rewriting 49 billion rows, and on 2026-12-01 that
        # mutation sat unscheduled for four and a half hours - the merge pool was 64 of 64 busy
        # with other datasets - with the whole ten-day load stopped behind it. It would recur on
        # every restart, and get worse as the staging grows.
        #
        # The mask costs a pool slot for seconds instead of hours. compact_staging OPTIMIZEs
        # before the swap, which applies it and drops the column; and a part that escapes
        # unmerged is a performance wart rather than a wrong answer, because masked rows are
        # invisible to every query including count(). mutations_sync = 2 still, so the re-fetch
        # cannot start while the removal is in flight.
        ch_query "DELETE FROM \`$DB\`.\`$sl\` WHERE \`$kc\` IN (
                      SELECT \`$kc\` FROM (SELECT DISTINCT \`$kc\` FROM \`$DB\`.\`$sl\`) AS l
                      LEFT ANTI JOIN (SELECT DISTINCT \`$kc\` FROM \`$DB\`.\`$sf\`) AS f USING (\`$kc\`))
                  SETTINGS mutations_sync = 2" \
            || die "$sl: could not clear the half-staged rows"
    fi
    ch_query "SELECT DISTINCT \`$kc\` FROM \`$DB\`.\`$sf\`" > "$have" || : > "$have"
}

# full_load <table> "<SELECT ...>" [client options]
# Loads a complete new version of <table> through a staging table and swaps it in
# partition by partition, so readers never see an empty or half-loaded table.
full_load() {
    local t="$1" q="$2"; shift 2
    local s; s="$(create_staging "$t")"
    ch_query "INSERT INTO \`$DB\`.\`$s\` $q" "$@"
    replace_from_staging "$t" "$s"
}

# full_load_file <table> <file> <format> [client options]   same, streaming a local file
full_load_file() {
    local t="$1" f="$2" fmt="$3"; shift 3
    local s; s="$(create_staging "$t")"
    ch_insert_file "$s" "$f" "$fmt" "$@"
    replace_from_staging "$t" "$s"
}

################################################################################
# Cloudflare R2 (S3 API) helpers. Raw/original data goes under raw/<dataset>/.
################################################################################

r2_configured() { [ -n "${R2_ACCOUNT_ID:-}" ] && [ -n "${R2_ACCESS_KEY_ID:-}" ] && [ -n "${R2_SECRET_ACCESS_KEY:-}" ]; }
r2_require() { require_config R2_ACCOUNT_ID R2_BUCKET R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY; }

# r2 <s3 subcommand and args>   e.g. r2 cp file s3://bucket/key
r2() {
    r2_require
    # AWS_PROFILE/AWS_SESSION_TOKEN must be unset, not empty: an empty profile name is an error in AWS CLI v2.
    env -u AWS_PROFILE -u AWS_SESSION_TOKEN \
        AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" \
        AWS_DEFAULT_REGION=auto AWS_REGION=auto \
        aws --endpoint-url "$R2_ENDPOINT" s3 "$@"
}

r2api() {
    r2_require
    env -u AWS_PROFILE -u AWS_SESSION_TOKEN \
        AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY" \
        AWS_DEFAULT_REGION=auto AWS_REGION=auto \
        aws --endpoint-url "$R2_ENDPOINT" s3api "$@"
}

r2_exists() { r2api head-object --bucket "$R2_BUCKET" --key "$1" >/dev/null 2>&1; }
r2_ls()     { r2 ls "s3://$R2_BUCKET/$1" "${@:2}"; }
r2_ls_keys(){ r2api list-objects-v2 --bucket "$R2_BUCKET" --prefix "$1" --query 'Contents[].Key' --output text 2>/dev/null | tr '\t' '\n' | grep -v '^None$' || true; }
# r2_upload <local file> <key>   (skips if the object exists with the same size)
# Raw mirroring is best-effort: without R2 configuration it only warns, so that
# datasets can still be populated on a machine without credentials (local testing).
r2_upload() {
    local f="$1" key="$2"
    if ! r2_configured; then warn "R2 not configured; not mirroring $key"; return 0; fi
    local remote_size
    remote_size="$(r2api head-object --bucket "$R2_BUCKET" --key "$key" --query ContentLength --output text 2>/dev/null || true)"
    if [ -n "$remote_size" ] && [ "$remote_size" = "$(stat -c %s "$f")" ]; then
        log "r2: $key already uploaded"; return 0
    fi
    r2 cp --no-progress "$f" "s3://$R2_BUCKET/$key" >/dev/null
}
# r2_upload_dir <local dir> <key prefix>
r2_upload_dir() { r2_configured || { warn "R2 not configured; not mirroring $2"; return 0; }; r2 sync --no-progress "$1" "s3://$R2_BUCKET/$2" >/dev/null; }
r2_download()   { r2 cp --no-progress "s3://$R2_BUCKET/$1" "$2" >/dev/null; }
r2_raw_prefix() { echo "raw/$DATASET/$1"; }

# SQL fragment to read objects from R2 inside ClickHouse: s3(<url>, <key>, <secret>[, <format>...])
# usage: ch_query "INSERT INTO t SELECT * FROM s3($(r2_s3_args 'raw/x/*.parquet'), 'Parquet')"
r2_s3_args() {
    r2_require
    printf "'%s/%s', '%s', '%s'" "$R2_BUCKET_URL" "$1" "$R2_ACCESS_KEY_ID" "$R2_SECRET_ACCESS_KEY"
}
r2_https_url() { printf '%s/%s' "$R2_BUCKET_URL" "$1"; }
# Anonymous public URL of an object (no signature): usable in url()/s3(..., NOSIGN) and by anyone.
r2_public_url() { printf '%s/%s' "$R2_PUBLIC_URL" "$1"; }

# ch_insert_local <table> "<SELECT for clickhouse local>" [clickhouse local options...]
# Transforms local files with clickhouse-local and streams the result (Native) into the writer.
# Set INSERT_QUERY_ID to name the server-side INSERT, so that drop_parts_of can undo it, and
# CH_INSERT_ARGS to pass settings to the insert rather than to the local reader - block sizes, for
# instance, which decide how many parts a load leaves behind for merges to clean up.
ch_insert_local() {
    local table="$1" query="$2"; shift 2
    ch_local "$@" --query "$query FORMAT Native" \
        | ch ${CH_INSERT_ARGS[@]+"${CH_INSERT_ARGS[@]}"} ${INSERT_QUERY_ID:+--query_id "$INSERT_QUERY_ID"} --query "INSERT INTO \`$DB\`.\`$table\` FORMAT Native"
}

# drop_parts_of <table> <query id>
# Removes the parts one INSERT created, by name, from system.part_log.
#
# A loader that reads someone else's server needs a way to undo half an insert: the network drops,
# the query dies, and the blocks that already committed are still in the table, so a retry would
# double them. With a partition per unit of work that was DROP PARTITION, but a partition per unit
# of work is thousands of partitions on a disk that manages five to ten object operations a second.
# This does the same job without them.
#
# The one thing it cannot undo is a part that has already been merged into a bigger one - the rows
# are then inside a part that also holds good data. Merges of parts this new take minutes and a
# failed insert is noticed in seconds, so in practice they are still there; when they are not, this
# says so and the dataset's monitor will see the row counts disagree.
drop_parts_of() {
    local table="$1" qid="$2" part failed=0
    ch_query "SYSTEM FLUSH LOGS" >/dev/null 2>&1 || true
    while IFS= read -r part; do
        [ -n "$part" ] || continue
        ch_query "ALTER TABLE \`$DB\`.\`$table\` DROP PART '$part'" >/dev/null 2>&1 || failed=$((failed + 1))
    done < <(ch_query "
        SELECT part_name FROM system.part_log
        WHERE database = '$DB' AND table = '$table' AND query_id = '$qid' AND event_type = 'NewPart'
        ORDER BY event_time" 2>/dev/null)
    [ "$failed" = 0 ] || warn "$table: $failed part(s) of $qid could not be dropped; they had already been merged"
}

# inserted_rows <query id>
# How many rows an INSERT actually wrote, from query_log; 0 if the query cannot be found.
#
# Every loader here keeps a ledger beside the table and the monitor reconciles the two, because the
# failure that matters is not an error - it is an insert that exits zero having written nothing, or
# one row instead of half a million. query_log is the only place that number exists, and it has to
# be flushed first: the insert has returned, but its log row may still be in memory.
#
# NOT FOUND IS NOT ZERO. The flush is best-effort (`|| true`), and on a busy writer the row can
# still be missing after it: on 2026-11-30 alexandria's 100,000-row insert finished at 01:02:59,
# this answered 0 at 01:03:07, and the loader dropped a good insert as empty. An insert that has
# returned always gets its QueryFinish row, so a missing row is waited for - up to
# INSERTED_ROWS_WAIT seconds (default 60) - and only then reported as 0.
inserted_rows() {
    local n waited=0
    while :; do
        ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
        n="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id = '$1' AND type = 'QueryFinish' ORDER BY event_time DESC LIMIT 1" 2>/dev/null)" || n=""
        [ -z "$n" ] || break
        [ "$waited" -lt "${INSERTED_ROWS_WAIT:-60}" ] || break
        sleep 5
        waited=$((waited + 5))
    done
    echo "${n:-0}"
}

# ch_insert_file <table> <file> <format> [client options...]   streams a file as-is into the writer
ch_insert_file() {
    local table="$1" file="$2" format="$3"; shift 3
    # NOTHING IS NOT AN ERROR. ClickHouse answers an empty input with "No data to insert" (code
    # 108), and under `set -e` that kills the loader outright. go died on it after two hours: a
    # chunk of 2,000 modules in which 1,989 were dead localhost-tunnel hostnames - *.lhr.life and
    # friends, ephemeral dev tunnels published to the module proxy and long gone - so the fetch
    # produced no files and no lines, and staging nothing at all is the correct outcome.
    #
    # This does not weaken any completeness check. Every corpus here measures what it got against
    # the index it asked for, at the end, and refuses to swap when too much is missing; a chunk
    # that yields nothing is counted there, where it means something.
    if [ ! -s "$file" ]; then
        log "$table: nothing to insert from $(basename "$file")"
        return 0
    fi
    ch "$@" --query "INSERT INTO \`$DB\`.\`$table\` FORMAT $format" < "$file"
}

################################################################################
# Downloading helpers
################################################################################

# fetch <url> <dest>   (resumable, retrying, skips a file we already have)
# A populate script is re-run often, and `wget --continue` still has to reach the server to learn that
# there is nothing to continue - on an endpoint that generates the file on request (Socrata, for one)
# that alone takes tens of minutes. So ask once with HEAD first: the same size, or a Last-Modified no
# newer than the local file (wget stamps it), means we already have it. FETCH_FORCE=1 downloads anyway.
fetch() {
    local url="$1" dest="$2"
    mkdir -p "$(dirname "$dest")"
    if [ -s "$dest" ] && [ "${FETCH_FORCE:-0}" != 1 ]; then
        local head len lm
        head="$(curl -fsSIL --max-time 120 "$url" 2>/dev/null || true)"
        len="$(sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+).*/\1/p' <<<"$head" | tail -n1)"
        lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' <<<"$head" | tr -d '\r' | tail -n1)"
        if [ -n "$len" ] && [ "$len" = "$(stat -c %s "$dest")" ]; then
            log "already downloaded: $(basename "$dest")"; return 0
        fi
        if [ -n "$lm" ] && [ "$(date -u -d "$lm" +%s 2>/dev/null || echo 0)" -le "$(stat -c %Y "$dest")" ]; then
            log "up to date: $(basename "$dest")"; return 0
        fi
    fi
    # Into a sibling .part, moved into place only on success, and never resumed across calls.
    #
    # The previous form wrote straight to "$dest" and asked both tools to resume: `wget
    # --continue -O` (which silently ignores --continue, because -O reopens the output at byte
    # zero) falling back to `curl -C -` (which does not ignore it). So a wget that died at 300
    # of 437 MB left that prefix in place and curl appended a *fresh* body to it from byte
    # 300 MB. These are mutable exports - DataSF rewrites the SFPD file every day - so a byte
    # offset into yesterday's body means nothing in today's, and the result is a file that is
    # the right size, parses for a million rows and then splits a word in half:
    # `...icious Mischief` as the first field of a record. sfpd_incidents failed that way
    # from 2026-11-13, with `Line feed found where delimiter (,) is expected` a million lines
    # in and no hint that the download was at fault.
    #
    # Both tools still retry internally; with -O each retry restarts from zero, which is slow
    # and correct. A download that needs real resume (textusenet's 408 GB tarballs) uses
    # `wget -P <dir>` directly and does not come through here.
    local part="$dest.part"
    rm -f "$part"
    if wget -q --tries=20 --waitretry=5 --timeout=60 -O "$part" "$url" \
       || curl -fsSL --retry 10 --retry-delay 5 -o "$part" "$url"; then
        mv -f "$part" "$dest"
    else
        rm -f "$part"
        return 1
    fi
}
# url_exists <url>
url_exists() { curl -fsSIL --max-time 60 "$1" >/dev/null 2>&1; }

# fetch_raw <url> <dest> <raw key>
# Downloads a source file and mirrors it to raw/ in the bucket, but takes it *from* that mirror when it
# is already there: some origins are slow to the point of absurdity (NYC Open Data generates its CSV on
# request and took 27 minutes for a 2.8 GB file we already had a copy of), and the mirror is a public,
# anonymous, fast endpoint. FETCH_FROM_ORIGIN=1 forces the origin.
fetch_raw() {
    local url="$1" dest="$2" key="$3"
    if [ "${FETCH_FROM_ORIGIN:-0}" != 1 ] && r2_configured && r2_exists "$key"; then
        log "fetching $(basename "$dest") from the raw mirror"
        fetch "$(r2_public_url "$key")" "$dest" && return 0
        warn "the mirror copy of $key could not be used; falling back to the origin"
    fi
    fetch "$url" "$dest"
    r2_upload "$dest" "$key"
}

################################################################################
# Date helpers (via clickhouse-local, so they work identically everywhere)
################################################################################

# Every clickhouse-local invocation in this repository goes through here, because the default is
# shared state. With no --path, `clickhouse local` puts its database in
# ~/.local/share/clickhouse-local and takes a lock on it, so a second one started while the first
# is still running dies with:
#
#     Code: 76. Cannot lock file .../clickhouse-local/status.
#     Another server instance in same directory is already running
#
# Which is fine on a laptop and wrong here, where a dozen loaders run at once. Found 2026-11-17:
# nyc_taxi finished its 1.3-billion-row table and then failed on the very next statement, because
# other datasets were loading at the same time. It had been a lottery until then, not a guarantee,
# which is the worst kind of bug to leave in place.
#
# A private directory per call, removed afterwards. $DATASETS_STATE_DIR rather than /tmp because
# a transform can spill, and that is where this host has room.
ch_local() {
    local dir rc=0
    dir="$(mktemp -d "${DATASETS_STATE_DIR:-${TMPDIR:-/tmp}}/ch-local-XXXXXX")" \
        || { warn "could not make a temporary directory for clickhouse local"; return 1; }
    clickhouse local --path "$dir" "$@" || rc=$?
    rm -rf "$dir"
    return $rc
}
chl() { ch_local "$@"; }
sql_scalar() { ch_local --query "SELECT $1" --output-format TSVRaw; }
# date_add <YYYY-MM-DD> <interval, e.g. '1 DAY'>
# Date32, not Date: Date starts at 1970-01-01 and silently clamps anything earlier to it, so a loop over
# a historical catalog would advance from 1900 straight to 1970 and then never move.
date_add() { sql_scalar "toDate32('$1') + INTERVAL $2"; }
today_utc() { date -u +%F; }

################################################################################
# Monitoring helpers: accumulate failures, exit non-zero at the end.
################################################################################

MONITOR_FAILURES=()
monitor_fail() { MONITOR_FAILURES+=("$*"); log "CHECK FAILED: $*"; }
monitor_ok()   { log "ok: $*"; }

# assert_query "<description>" "<SQL returning a single 1/0>"
# A check that could not be run is not a check that failed, and reporting it as one turns a busy
# writer into a page. Errors that are plainly about the server being busy rather than about the data -
# the disk connection group being full, a timeout, a socket that would not open - are retried a few
# times, and if they still will not run, said so in those words.
# A health check is also capped at 8 GB: it reads tables of a trillion rows, and one careless
# uniqExact over a high-cardinality key took 121 GiB of the server's 165 and had the overcommit
# tracker kill it - along with everything else that wanted memory at that moment. A check that needs
# more than 8 GB is a check that is written wrong, and it should fail saying so rather than take the
# writer down with it.
assert_query() {
    local desc="$1" q="$2" r attempt=0
    while :; do
        if r="$(ch_query "$q" --max_memory_usage 8000000000 2>&1)"; then break; fi
        case "$r" in
            *"connections in group"*|*"Cannot assign requested address"*|*TIMEOUT_EXCEEDED*|*NETWORK_ERROR*|*SOCKET_TIMEOUT*)
                attempt=$((attempt + 1))
                if [ "$attempt" -lt 3 ]; then sleep $((attempt * 20)); continue; fi
                monitor_fail "$desc: could not run, the server is not answering ($(printf '%s' "$r" | head -1 | cut -c1-160))"
                return ;;
            *)
                monitor_fail "$desc: query error: $r"; return ;;
        esac
    done
    if [ "$r" = 1 ]; then monitor_ok "$desc"; else monitor_fail "$desc (result: $r)"; fi
}
# assert_unique <table> <key expression> [<description>]
# "No two rows share this key", for tables too large to ask it the obvious way.
#
# `SELECT count() = uniqExact(k) FROM t` is the natural phrasing and it is the one that blows
# the harness's 8 GB cap: uniqExact over a billion distinct keys is a billion-entry hash set
# held whole, and an aggregate with no GROUP BY has nowhere to spill to. Eight monitors failed
# on exactly that and had therefore been checking nothing since the tables grew.
#
# Phrased as a GROUP BY it is the same question and it can spill: external aggregation writes
# the hash table to disk in pieces, so memory is bounded and the answer stays exact.
# optimize_aggregation_in_order costs nothing when the key is not a sort-key prefix and makes
# the whole thing streaming when it is.
assert_unique() {
    # Not `desc="${3:-$t: $2 is unique}"` on the same line: `local` declares all three names
    # before assigning any of them, so under `set -u` the default referring to `$t` fails with
    # "t: unbound variable". It never showed because every caller so far passed a description.
    local t="$1" key="$2" desc="${3:-}"
    [ -n "$desc" ] || desc="$t: $key is unique"
    table_exists "$t" || { monitor_fail "table $t does not exist"; return; }
    assert_query "$desc" \
        "SELECT max(c) = 1 FROM (SELECT count() AS c FROM \`$DB\`.\`$t\` GROUP BY $key
          SETTINGS max_bytes_before_external_group_by = 3000000000,
                   optimize_aggregation_in_order = 1)"
}

# assert_min_rows <table> <min rows>
assert_min_rows() {
    local t="$1" n="$2"
    table_exists "$t" || { monitor_fail "table $t does not exist"; return; }
    assert_query "$t has at least $n rows" "SELECT count() >= $n FROM \`$DB\`.\`$t\`"
}
# assert_fresh <table> <time column> <max age, e.g. '3 HOUR'>
assert_fresh() {
    local t="$1" col="$2" age="$3"
    table_exists "$t" || { monitor_fail "table $t does not exist"; return; }
    assert_query "$t is fresh ($col within $age)" "SELECT max($col) >= now() - INTERVAL $age FROM \`$DB\`.\`$t\`"
}
# assert_no_gaps <table> <date/time column> <granularity: DAY|HOUR> <since>
assert_no_gaps() {
    local t="$1" col="$2" gran="$3" since="$4"
    assert_query "$t has no missing ${gran}s since $since" "
        WITH (SELECT groupUniqArray(toStartOfInterval($col, INTERVAL 1 $gran)) FROM \`$DB\`.\`$t\` WHERE $col >= toDateTime('$since')) AS present
        SELECT length(arrayFilter(x -> NOT has(present, x),
            arrayMap(i -> toStartOfInterval(toDateTime('$since') + INTERVAL i $gran, INTERVAL 1 $gran),
                     range(toUInt32(dateDiff('$(echo "$gran" | tr 'A-Z' 'a-z')', toDateTime('$since'), now() - INTERVAL 1 $gran)))))) = 0"
}
monitor_finish() {
    if [ ${#MONITOR_FAILURES[@]} -gt 0 ]; then
        printf '%s: %d check(s) failed:\n' "$DATASET" "${#MONITOR_FAILURES[@]}"
        printf '  - %s\n' "${MONITOR_FAILURES[@]}"
        exit 1
    fi
    printf '%s: all checks passed\n' "$DATASET"
}

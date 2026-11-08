#!/usr/bin/env bash
# Runs a dataset script, locally or on the shared EC2 machine.
#
#   lib/run.sh <dataset> <populate|update|monitor> [--local] [-- <script args>]
#
# The script header decides where it runs:
#   # runner: inline   -> runs right here
#   # runner: machine  -> runs on the shared EC2 machine (created/resized on demand,
#                        see lib/ec2.sh), unless we already are on it or --local is given.
#
# Output goes to the terminal and to logs/<dataset>-<action>.log.

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

usage() { sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 1; }

[ $# -ge 2 ] || usage
dataset="$1"; action="$2"; shift 2
force_local=0
args=()
while [ $# -gt 0 ]; do
    case "$1" in
        --local) force_local=1 ;;
        --) shift; args+=("$@"); break ;;
        *) args+=("$1") ;;
    esac
    shift
done

# A name, not a path - the check is against `..` and the like, not against the vocabulary.
# populate, update and monitor are the three every dataset has; a dataset may add another when
# it has work that genuinely does not belong to any of them (wikistat/pagecounts loads a
# different table from a different source and must not queue behind the pageviews backfill).
# The missing-script error on the next line catches a typo with a better message than a list
# would, which is what the list was for.
case "$action" in
    *[!A-Za-z0-9_-]*|'') die "action must be a plain name, got: $action" ;;
esac
script="$REPO_ROOT/$dataset/$action/run.sh"
[ -f "$script" ] || die "no such script: $dataset/$action/run.sh"
[ -x "$script" ] || chmod +x "$script"

runner="$(script_meta "$script" runner)"; : "${runner:=inline}"
mode="$(script_meta "$script" mode)"; : "${mode:=once}"
timeout_="$(script_meta "$script" timeout)"
cpu="$(script_meta "$script" cpu)"
memory="$(script_meta "$script" memory)"
disk="$(script_meta "$script" disk)"

if [ "$runner" = machine ] && [ "$force_local" = 0 ] && ! on_machine; then
    log "$dataset/$action runs on the shared machine (cpu>=${cpu:-4}, memory>=${memory:-16G}, disk>=${disk:-100G})"
    ensure_args=()
    [ -z "$cpu" ]    || ensure_args+=(--cpu "$cpu")
    [ -z "$memory" ] || ensure_args+=(--memory "$memory")
    [ -z "$disk" ]   || ensure_args+=(--disk "$disk")
    "$LIB_DIR/ec2.sh" ensure "${ensure_args[@]}" >/dev/null
    remote_cmd="cd /opt/datasets && git pull -q --ff-only && lib/run.sh $(printf '%q ' "$dataset" "$action" --local "${args[@]}")"
    if [ "$mode" = daemon ]; then
        # Daemons are supervised by cron on the machine; just make sure cron is installed and kick it once.
        remote_cmd="$remote_cmd; sudo lib/cron.sh install >/dev/null; nohup lib/run.sh $(printf '%q ' "$dataset" "$action" --local) >/dev/null 2>&1 & echo started"
    fi
    exec "$LIB_DIR/ec2.sh" exec "$remote_cmd"
fi

mkdir -p "$DATASETS_LOG_DIR"
logfile="$DATASETS_LOG_DIR/$dataset-$action.log"
cmd=("$script" "${args[@]}")
[ -z "$timeout_" ] || cmd=(timeout --signal=TERM --kill-after=60 "$timeout_" "${cmd[@]}")

log "running $dataset/$action (runner=$runner mode=$mode) -> $logfile"
set +e
"${cmd[@]}" 2>&1 | tee -a "$logfile"
rc=${PIPESTATUS[0]}
set -e
exit "$rc"

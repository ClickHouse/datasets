#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every CAIDA public dataset this collection carries. Smallest first, so the dimension tables that
# make the big ones useful are there before prefix2as spends a day grinding.
#
#   CAIDA_JOBS=6                   units in flight (default 6)
#   CAIDA_KINDS="as_relationships_1"   only these kinds
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    caida_load_unit "$2" "$3"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT kind || ' ' || stem || ' ' || toString(length(days)) FROM \`$DB\`.caida_files FINAL" \
    2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for kind in $CAIDA_KINDS; do
    n=0
    while IFS= read -r stem; do
        [ -n "$stem" ] || continue
        loaded="$(awk -v k="$kind $stem " '$0 ~ "^" k {print $3}' "$done_f")"
        case "$kind" in
            prefix2as_*)
                # A month is done when every day the listing knows of is in the ledger. Only the
                # current month is ever short, which is what brings it back each day.
                available="$(caida_listing "$CAIDA_BASE/$(caida_prefix2as_dir "$kind")/${stem:0:4}/${stem:4:2}/" \
                             | grep -oE '[0-9]{8}' | sort -u | grep -c . || true)"
                [ "${loaded:-0}" -ge "${available:-0}" ] && continue ;;
            *)  [ -n "$loaded" ] && continue ;;
        esac
        units+=("$kind $stem"); n=$((n + 1))
    done < <(caida_units "$kind")
    log "$kind: $n unit(s) to load"
done
[ ${#units[@]} -gt 0 ] || { log "everything is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} unit(s) to load, $CAIDA_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$CAIDA_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows caida_prefix2as) prefix2as, $(table_rows caida_as_relationships) relationships"

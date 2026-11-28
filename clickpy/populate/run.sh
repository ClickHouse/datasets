#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Copies ClickPy's pypi.pypi (every PyPI download since 2016-01-22, 3.79 trillion rows on 2026-11-28) from the ClickHouse Cloud service in CLICKPY_CH_*, in project ranges, building the aggregates from each range as it lands.
#
# THE SOURCE IS LIVE: ClickPy loads the previous day every night (~02:10 UTC), 5-6 billion rows a
# day by late 2026. So the copy is pinned to a cutoff, the day before yesterday when the first run
# starts, kept in the state dir and reused by every later run; update/run.sh takes the days after.
#
# A unit is a range of the source's sort key, (project, date, ...): a range of projects packed to
# about CLICKPY_UNIT_ROWS rows, or, for a project bigger than that on its own (boto3 alone is 78
# billion rows), a range of that project's days. Either way it is a primary key range at the
# source and here. The plan is computed once from the source's per-day counts and cached; the
# counts only shape the plan - the ranges are contiguous and open at both ends, so every row
# belongs to exactly one unit whatever they got wrong, and each unit is checked against the raw
# table's own count.
#
# Units are staged locally, verified, then inserted with deduplication tokens (lib.sh, cp_load_unit),
# so an interrupted run simply runs again. CLICKPY_ONLY=<n> loads unit n of the plan and stops: the
# whole path on one unit, for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
cp_prepare

TARGET="${CLICKPY_UNIT_ROWS:-2000000000}"
PAR="${CLICKPY_PARALLEL:-3}"

cutoff="$(state_get cutoff)"
if [ -z "$cutoff" ]; then
    cutoff="$(date -u -d '2 days ago' +%F)"
    state_set cutoff "$cutoff"
fi
log "copying every day up to and including $cutoff"

plan="$STATE_DIR/units.tsv"
if [ ! -s "$plan" ]; then
    log "planning units of about $(printf "%'d" "$TARGET") rows from the source's per-day counts"
    tmp="$WORK_DIR/plan"; mkdir -p "$tmp"
    CLICKPY_CLOUD_THREADS=8 cp_cloud --query "
        SELECT hex(project), sum(count) FROM \`$CLOUD_DB\`.pypi_downloads_per_day
        WHERE date <= '$cutoff' GROUP BY project ORDER BY project FORMAT TSV" > "$tmp/projects.tsv" \
        || die "could not read the per-project counts"
    [ -s "$tmp/projects.tsv" ] || die "the per-project counts are empty"
    cp_pack "$TARGET" - "$cutoff" < "$tmp/projects.tsv" > "$tmp/packed.tsv"
    big="$(awk -F'\t' '$1 == "BIG" { printf "%s%s", (n++ ? "," : ""), "unhex('\''" $2 "'\'')" }' "$tmp/packed.tsv")"
    : > "$tmp/split.tsv"
    if [ -n "$big" ]; then
        CLICKPY_CLOUD_THREADS=8 cp_cloud --query "
            SELECT hex(project), date, sum(count) FROM \`$CLOUD_DB\`.pypi_downloads_per_day
            WHERE project IN ($big) AND date <= '$cutoff' GROUP BY project, date ORDER BY project, date FORMAT TSV" \
            | cp_split_big "$TARGET" | cp_bound - "$cutoff" > "$tmp/split.tsv" \
            || die "could not split the big projects"
        [ -s "$tmp/split.tsv" ] || die "splitting the big projects produced nothing"
    fi
    { awk -F'\t' '$1 != "BIG"' "$tmp/packed.tsv"; cat "$tmp/split.tsv"; } > "$plan.tmp"
    mv "$plan.tmp" "$plan"
    log "$(wc -l < "$plan") units: $(grep -c '' "$tmp/split.tsv") of them date ranges of $(awk -F'\t' '$1 == "BIG"' "$tmp/packed.tsv" | wc -l) big projects"
fi

if [ -n "${CLICKPY_ONLY:-}" ]; then
    IFS=$'\t' read -r lo hi dlo dhi < <(sed -n "${CLICKPY_ONLY}p" "$plan")
    [ -n "${lo:-}" ] || die "no unit $CLICKPY_ONLY in the plan"
    cp_load_unit "p$CLICKPY_ONLY" "$lo" "$hi" "$dlo" "$dhi" || die "unit $CLICKPY_ONLY failed"
    log "unit $CLICKPY_ONLY loaded: $(cp_cond "$lo" "$hi" "$dlo" "$dhi"); CLICKPY_ONLY is set, so stopping here"
    exit 0
fi

# Already there after an earlier run of this; update refreshes it every day.
[ "$(table_rows clickpy_projects)" != 0 ] || cp_refresh_small

log "$(wc -l < "$plan") units, $(find "$STATE_DIR/units.done.d" -name 'p*' 2>/dev/null | wc -l) done, $PAR at a time"
cp_run_units "$plan" "$PAR" p || die "not every unit is done; re-run to continue"

want="$(CLICKPY_CLOUD_THREADS=8 cp_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.pypi WHERE date <= '$cutoff'")" || die "could not count the source"
got="$(ch_query "SELECT count() FROM \`$DB\`.clickpy_pypi WHERE date <= '$cutoff'")"
[ "$got" = "$want" ] || die "clickpy_pypi has $got rows up to $cutoff, the source $want"
cp_rebuild_totals
state_set populated "$cutoff"
log "done: $(printf "%'d" "$got") downloads up to $cutoff, the same count as the source"

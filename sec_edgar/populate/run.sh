#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 20G
# Everything: the filing index since 1993 (136 quarterly files, 345 MB, 27.5 M filings), the
# company register and filing details (submissions.zip, 1.6 GB, a million filers, 27.5 M
# filings), and every zip of the insider, 13F and Form D data sets (212 zips, 4.2 GB, about 330 M
# rows, most of them 13F holdings). A few hours, most of it inserting 13F holdings.
#
#   SEC_PARTS="insider 13f"   only these parts (index, companies, insider, 13f, formd)
#   SEC_ONLY=2024q1           only this unit of the data sets (smoke test)
#   SEC_JOBS=2                two data-set zips at a time (default one)
#
# Safe to interrupt: the index and the company register are rebuilt in staging tables and
# swapped in, and a data-set zip is recorded in sec_edgar_units only once every table of it has
# loaded - an interrupted one is undone by query id the next time it is attempted.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One zip, in a process of its own; see sec_load_family.
if [ "${1:-}" = "--unit" ]; then
    sec_load_unit "$2" "$3" "$4"
    exit $?
fi

ensure_prereqs clickhouse curl unzip
create_tables
sec_start_run

parts="${SEC_PARTS:-index companies insider 13f formd}"
for p in $parts; do
    case "$p" in
        index)     sec_index_run 1 ;;
        companies) sec_companies_run 1 ;;
        insider|13f|formd) sec_load_family "$p" ;;
        *) die "unknown part $p" ;;
    esac
done
log "done: $(table_rows sec_edgar_filings) filings, $(table_rows sec_edgar_companies) filers, $(ch_query "SELECT uniqExact(family, unit) FROM \`$DB\`.sec_edgar_units") data-set zips"

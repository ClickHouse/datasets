#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# disk: 600G
# Two archives, loaded independently and both idempotent, so this can be re-run at any point.
#
#   usenet_articles       the UTZOO tapes, 1982-1991. A 1.65 GB squashfs, 11 GB unpacked,
#                         2.1 million articles, replaced whole. About twenty minutes.
#   usenet_text_articles  the text spool, 2003-2021. 1,914 tarballs and 0.98 TB off the
#                         Internet Archive, about a billion articles, appended a tarball at a
#                         time against the usenet_text_tarballs ledger. Days, and restartable:
#                         re-running skips every tarball the ledger already has.
#
# USENET_TEXT_SKIP=1 loads only the tapes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3 unsquashfs aria2 pigz
create_tables

if [ "$(table_rows usenet_articles)" = 0 ] || [ "${USENET_FORCE_TAPES:-0}" = 1 ]; then
    img="$WORK_DIR/utzoo.sqsh"
    fetch "$USENET_URL" "$img"
    usenet_load "$img"
    rm -f "$img"
else
    log "usenet_articles: $(printf "%'d" "$(table_rows usenet_articles)") articles already loaded"
fi

[ "${USENET_TEXT_SKIP:-0}" = 1 ] || usenet_text_load

log "done: $(printf "%'d" "$(table_rows usenet_articles)") tape articles, $(printf "%'d" "$(table_rows usenet_text_articles)") spool articles"

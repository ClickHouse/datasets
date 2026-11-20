#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 20G
# Imports the September 2023 reverse DNS scan from the ClickHouse Cloud service that holds it.
#
# The scan itself is not repeated here and could not be: it took ten days of DNS-over-HTTPS
# queries against Cloudflare's resolver to produce, and what survives is the parsed result. This
# dataset is static - there is no update script, and the `time` column spans the ten days of the
# original run rather than anything that advances.
#
# Copied one /8 at a time rather than as a single 1.3-billion-row stream. The source is a Cloud
# service reached over the public internet, and 256 short queries survive a blip that one query
# lasting twenty minutes would not. Each chunk is a primary key range on both ends, because the
# source table is sorted by ip as ours is.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
for v in REVERSEDNS_CH_HOST REVERSEDNS_CH_USER REVERSEDNS_CH_PASSWORD; do
    [ -n "${!v:-}" ] || die "$v is not set (see config.env)"
done
create_tables

src="$(rdns_source_rows)"
[ "${src:-0}" -gt 0 ] || die "the source table reports $src rows"
log "source has $(printf "%'d" "$src") rows in $RDNS_SRC_DB.$RDNS_SRC_TABLE"

s="$(create_staging reversedns)"
for o in $(seq 0 255); do
    rdns_load_octet "$s" "$o"
    [ $(( (o + 1) % 32 )) -ne 0 ] || log "through $o.255.255.255: $(printf "%'d" "$(table_rows "$s")") rows"
done

got="$(table_rows "$s")"
# The source is static, so this is an equality and not a threshold. Anything else means a chunk
# went missing or arrived twice, and publishing that would be worse than failing here.
[ "$got" = "$src" ] || die "copied $got rows, the source has $src"

compact_staging "$s"
replace_from_staging reversedns "$s"
log "done: $(printf "%'d" "$(table_rows reversedns)") rows"

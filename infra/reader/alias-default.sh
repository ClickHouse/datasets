#!/usr/bin/env bash
# Replaces the tables of the `default` database on play.clickhouse.com that have a complete
# counterpart in `datasets` with Alias tables. Run it on each server; it can be
# repeated, and leaves the tables that are aliases already:
#
#   ssh -p 222 ubuntu@<host> 'bash -s' < infra/reader/alias-default.sh
#
# The previous tables are not dropped: they are exchanged, atomically, into the database `default_old`.
# To undo one: EXCHANGE TABLES default.<name> AND default_old.<name>.
#
# An Alias resolves its target by name at query time, so it survives the re-attach of attach-cached.sh
# and a start of the server while `datasets` is not attached yet. A user needs the grant on both tables.
#
# Not replaced, because the counterpart is less complete, has other columns or another content:
# covid (390,711 keys are not in covid19), trips, rdns, dns, dns2, pypi, minicrawl, ookla.
# The static copies were compared by a hash of every column on 2026-12-29 and are equal, except the last
# digit of ypos in menu_item and menu_item_denorm, and 8 malformed rows of cell_towers, dated 1970.
set -euo pipefail

CLICKHOUSE="${CLICKHOUSE:-clickhouse}"
# stdin is closed: with `bash -s` it is this script.
client() { "$CLICKHOUSE" client "$@" < /dev/null; }
engine() { client --query "SELECT engine FROM system.tables WHERE database = '$1' AND name = '$2'"; }

client --query "CREATE DATABASE IF NOT EXISTS default_old"

# <table in default> <table in datasets>
while read -r name target; do
    current="$(engine default "$name")"
    [ "$current" != Alias ] || { echo "$name: is an alias already"; continue; }
    [ -n "$(engine datasets "$target")" ] || { echo "$name: datasets.$target does not exist" >&2; exit 1; }
    [ -n "$current" ] || { echo "$name: is not on this server"; continue; }
    client --query "CREATE TABLE IF NOT EXISTS default_old.$name ENGINE = Alias('datasets', '$target')"
    [ "$(engine default_old "$name")" = Alias ] || { echo "default_old.$name is not an alias" >&2; exit 1; }
    client --query "EXCHANGE TABLES default.$name AND default_old.$name"
    echo "$name: replaced with an alias of datasets.$target"
done <<'TABLES'
uk_price_paid uk_price_paid
ontime ontime
tranco tranco
cisco_umbrella cisco_umbrella
hackernews hackernews
hackernews_history hackernews
hackernews_changes_items hackernews_changes
hackernews_changes_profiles hackernews_user_changes
hackernews_top hackernews_top
github_events github_events
hits metrica_hits_compatible
hits2 metrica_hits_compatible
lineorder ssb_sf10_lineorder
stock stocks_daily
cell_towers cell_towers
dish menus_dish
menu menus_menu
menu_item menus_menu_item
menu_item_denorm menus_menu_item_denorm
menu_page menus_menu_page
TABLES

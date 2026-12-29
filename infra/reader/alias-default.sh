#!/usr/bin/env bash
# Replaces the tables of the `default` database on play.clickhouse.com that have a complete and
# independently updated counterpart in `datasets` with Alias tables. Run it on each server; it can be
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
# covid (390,711 keys are not in covid19), trips, rdns, dns, dns2, pypi, minicrawl, ookla. And the static
# copies, which nothing updates: hits, menu*, dish, lineorder, stock, cell_towers.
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
    if [ -z "$current" ]; then
        client --query "CREATE TABLE default.$name ENGINE = Alias('datasets', '$target')"
    else
        client --query "CREATE TABLE IF NOT EXISTS default_old.$name ENGINE = Alias('datasets', '$target')"
        [ "$(engine default_old "$name")" = Alias ] || { echo "default_old.$name is not an alias" >&2; exit 1; }
        client --query "EXCHANGE TABLES default.$name AND default_old.$name"
    fi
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
TABLES

#!/usr/bin/env bash
# Deterministic UUID for a table of the collection (UUID v5 of the table name).
# Every table definition in this repository carries its UUID so that the same
# statement works for creating the table on the writer and for attaching it elsewhere.
#   lib/table-uuid.sh <table_name>
[ $# -eq 1 ] || { echo "usage: lib/table-uuid.sh <table_name>" >&2; exit 1; }
uuidgen --sha1 --namespace @url --name "https://github.com/ClickHouse/datasets/$1"

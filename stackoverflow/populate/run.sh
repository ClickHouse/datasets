#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the Parquet snapshot (April 2024) from the ClickHouse documentation bucket, server-side.
# For newer data run update/run.sh, which converts the quarterly XML dumps from archive.org.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
B="https://datasets-documentation.s3.eu-west-3.amazonaws.com/stackoverflow/parquet"
full_load stackoverflow_posts       "SELECT * FROM s3('$B/posts/*.parquet', NOSIGN) SETTINGS max_insert_threads = 8"
full_load stackoverflow_votes       "SELECT * FROM s3('$B/votes/*.parquet', NOSIGN) SETTINGS max_insert_threads = 8"
full_load stackoverflow_comments    "SELECT * FROM s3('$B/comments/*.parquet', NOSIGN) SETTINGS max_insert_threads = 8"
full_load stackoverflow_users       "SELECT Id, toInt32OrZero(toString(Reputation)) AS Reputation, CreationDate, DisplayName, LastAccessDate, AboutMe, Views, UpVotes, DownVotes, WebsiteUrl, Location, AccountId FROM s3('$B/users.parquet', NOSIGN)"
full_load stackoverflow_badges      "SELECT * FROM s3('$B/badges.parquet', NOSIGN)"
full_load stackoverflow_postlinks   "SELECT * FROM s3('$B/postlinks.parquet', NOSIGN)"
full_load stackoverflow_posthistory "SELECT * FROM s3('$B/posthistory/*.parquet', NOSIGN) SETTINGS max_insert_threads = 8"
state_set dump_version "parquet-2024-04"
log "done: $(table_rows stackoverflow_posts) posts"

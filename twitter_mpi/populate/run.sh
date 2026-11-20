#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 60G
# mode: once
# timeout: 48h
# Loads the LDBC Graphalytics twitter_mpi graph: 52,579,682 vertices, 1,963,263,821 directed
# edges, and the reference output of each of the five algorithms the benchmark defines.
#
# Two sources for one dataset, and the split is on purpose. The graph itself comes from the
# Parquet renderings LDBC published in February 2026 - 5.4 GB against 29.6 GB of the original
# whitespace-separated text, read straight from the URL with no local copy. The reference outputs
# exist only inside the tar.zst, so that is fetched too.
#
# Static: the graph is a 2010 crawl and the archive has not changed since 2016.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl zstd tar
create_tables
cd "$WORK_DIR"

PARQUET=https://datasets.ldbcouncil.org/graphalytics-parquet
ARCHIVE=https://datasets.ldbcouncil.org/graphalytics/twitter_mpi.tar.zst

if [ "$(table_rows twitter_mpi_vertices)" = 0 ]; then
    full_load twitter_mpi_vertices "SELECT toUInt32(id) AS id FROM url('$PARQUET/twitter_mpi-v.parquet', Parquet)"
    log "twitter_mpi_vertices: $(printf "%'d" "$(table_rows twitter_mpi_vertices)") rows"
else
    log "twitter_mpi_vertices: already loaded"
fi

if [ "$(table_rows twitter_mpi_edges)" = 0 ]; then
    # The one big read. max_insert_threads matters more than max_threads here: the Parquet row
    # groups decode in parallel but the sort into (source, target) is what costs.
    full_load twitter_mpi_edges "SELECT toUInt32(source) AS source, toUInt32(target) AS target
        FROM url('$PARQUET/twitter_mpi-e.parquet', Parquet)" \
        --max_insert_threads 8 --max_threads 16 --max_memory_usage 60000000000
    log "twitter_mpi_edges: $(printf "%'d" "$(table_rows twitter_mpi_edges)") rows"
else
    log "twitter_mpi_edges: already loaded"
fi

if [ "$(table_rows twitter_mpi_reference)" = 0 ]; then
    [ -s twitter_mpi.tar.zst ] || { log "fetching the archive (6.1 GB)"; fetch "$ARCHIVE" twitter_mpi.tar.zst; }
    # One pass over the archive for all five, rather than five passes over 6 GB of zstd.
    log "extracting the reference outputs"
    rm -f twitter_mpi-{BFS,CDLP,LCC,PR,WCC}
    zstd -dc twitter_mpi.tar.zst | tar -x twitter_mpi-BFS twitter_mpi-CDLP twitter_mpi-LCC twitter_mpi-PR twitter_mpi-WCC
    s="$(create_staging twitter_mpi_reference)"
    for a in BFS CDLP LCC PR WCC; do
        [ -s "twitter_mpi-$a" ] || die "twitter_mpi-$a is missing from the archive"
        # Each line is "<vertex> <value>". BFS writes 9223372036854775807 for a vertex it never
        # reached - the largest Int64, which a Float64 cannot hold exactly; it becomes inf, which
        # is both representable and what the sentinel meant.
        ch_insert_local "$s" "
            SELECT lower('$a')::Enum8('bfs' = 1, 'cdlp' = 2, 'lcc' = 3, 'pr' = 4, 'wcc' = 5) AS algorithm,
                   toUInt32(splitByChar(' ', line)[1]) AS vertex,
                   if(splitByChar(' ', line)[2] = '9223372036854775807', inf, toFloat64(splitByChar(' ', line)[2])) AS value
            FROM file('twitter_mpi-$a', LineAsString)" --max_threads "$(nproc)"
        log "$a: $(printf "%'d" "$(table_rows "$s")") rows staged so far"
        rm -f "twitter_mpi-$a"
    done
    replace_from_staging twitter_mpi_reference "$s"
    log "twitter_mpi_reference: $(printf "%'d" "$(table_rows twitter_mpi_reference)") rows"
else
    log "twitter_mpi_reference: already loaded"
fi
log "done"

#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# Static since 2016, so these are equalities - but they are the counts of what is actually
# shipped, which differ from what LDBC's properties file and KONECT both state. The vertex list
# holds 52,579,678 against their 52,579,682, and the edge list 1,963,263,508 against their
# 1,963,263,821. The edge gap is exactly KONECT's 313 self-loops, which Graphalytics strips.
assert_query "the graph has all 1,963,263,508 edges" "SELECT count() = 1963263508 FROM \`$DB\`.twitter_mpi_edges"
assert_query "the vertex list has 52,579,678 rows" "SELECT count() = 52579678 FROM \`$DB\`.twitter_mpi_vertices"
# Direction: KONECT gives a maximum in-degree of 3,503,656 and out-degree of 779,958. They differ
# by a factor of four and a half, so getting them the wrong way round is the mistake this catches.
assert_query "maximum in-degree is 3,503,656" "SELECT max(c) = 3503656 FROM (SELECT count() AS c FROM \`$DB\`.twitter_mpi_edges GROUP BY target)"
assert_query "maximum out-degree is 779,958" "SELECT max(c) = 779958 FROM (SELECT count() AS c FROM \`$DB\`.twitter_mpi_edges GROUP BY source)"
# All five reference outputs, each covering every vertex it was computed over.
assert_query "no self-loops" "SELECT count() = 0 FROM \`$DB\`.twitter_mpi_edges WHERE source = target"
assert_query "all five algorithms are present" "SELECT count() = 5 FROM (SELECT DISTINCT algorithm FROM \`$DB\`.twitter_mpi_reference)"
assert_query "every algorithm covers the same vertices" "SELECT uniqExact(c) = 1 FROM (SELECT count() AS c FROM \`$DB\`.twitter_mpi_reference GROUP BY algorithm)"
# bfs is the only one with infinities, and it must have some: a graph this sparse is not reachable
# in its entirety from one arbitrary vertex.
assert_query "only bfs has unreachable vertices" "SELECT countIf(isInfinite(value) AND algorithm != 'bfs') = 0 AND countIf(isInfinite(value) AND algorithm = 'bfs') > 0 FROM \`$DB\`.twitter_mpi_reference"
monitor_finish

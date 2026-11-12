#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "1,031,291,298 graphs, which is every one on up to eleven vertices" \
    "SELECT count() = 1031291298 FROM \`$DB\`.small_graphs"
assert_query "each n has exactly the number McKay's table says" \
    "SELECT count() = 0 FROM (
         SELECT g.n AS n, g.c AS got, toUInt64(c.all_graphs) AS want
         FROM (SELECT n, count() AS c FROM \`$DB\`.small_graphs GROUP BY n) AS g
         INNER JOIN \`$DB\`.small_graph_counts AS c ON c.n = g.n AND c.edges IS NULL
         WHERE got != want)"
assert_query "and so does each (n, edges) cell" \
    "SELECT count() = 0 FROM (
         SELECT g.n AS n, g.e AS e, g.c AS got, toUInt64(c.all_graphs) AS want
         FROM (SELECT n, edges AS e, count() AS c FROM \`$DB\`.small_graphs GROUP BY n, e) AS g
         INNER JOIN \`$DB\`.small_graph_counts AS c ON c.n = g.n AND c.edges = g.e
         WHERE got != want)"
assert_query "connected counts match too" \
    "SELECT count() = 0 FROM (
         SELECT g.n AS n, g.c AS got, toUInt64(c.connected) AS want
         FROM (SELECT n, count() AS c FROM \`$DB\`.small_graphs WHERE components = 1 GROUP BY n) AS g
         INNER JOIN \`$DB\`.small_graph_counts AS c ON c.n = g.n AND c.edges IS NULL
         WHERE got != want)"

# The strongest check in this dataset, and it tests the enumeration and the automorphism counts
# at the same time. Every unlabelled graph on n vertices stands for n!/|Aut(G)| labelled ones
# (the orbit-stabiliser theorem), and the labelled graphs on n vertices are all 2^C(n,2) ways of
# choosing the edges. So the sum of n!/automorphisms over each n must be exactly a power of two.
# If one graph were missing, duplicated, or had the wrong group order, this would not hold.
assert_query "sum of n!/|Aut| is 2^C(n,2) for every n" \
    "SELECT count() = 0 FROM (
         SELECT n, sum(intDiv(toUInt64(factorial(n)), toUInt64(automorphisms))) AS labelled
         FROM \`$DB\`.small_graphs GROUP BY n
         HAVING labelled != bitShiftLeft(toUInt64(1), intDiv(n * (n - 1), 2)))"

# Cheap internal consistency: the bit set and the edge count have to agree, and so do the
# degrees with the edges.
assert_query "bitCount(code) is the edge count, for all of them" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs WHERE bitCount(code) != edges"
assert_query "no graph uses a bit outside its own triangle" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs
     WHERE bitAnd(code, bitNot(bitShiftLeft(toUInt64(1), intDiv(n * (n - 1), 2)) - 1)) != 0"
assert_query "min degree never exceeds max degree, and max degree never reaches n" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs WHERE min_degree > max_degree OR max_degree >= n"
assert_query "disconnected means no radius and no diameter" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs
     WHERE (components > 1) != (radius = -1) OR (components > 1) != (diameter = -1)"
assert_query "regular is exactly min degree = max degree" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs WHERE regular != (min_degree = max_degree)"
assert_query "bipartite graphs have no triangles and no odd girth" \
    "SELECT count() = 0 FROM \`$DB\`.small_graphs WHERE bipartite = 1 AND (triangles > 0 OR girth % 2 = 1)"

# Named graphs, as a check that the invariants mean what the column names say. The Petersen
# graph is the unique 3-regular graph on ten vertices with girth five, and it is
# vertex-transitive with a group of order 120.
assert_query "the Petersen graph is there, once" \
    "SELECT count() = 1 AND any(automorphisms) = 120 AND any(orbits) = 1
     FROM \`$DB\`.small_graphs
     WHERE n = 10 AND regular = 1 AND max_degree = 3 AND girth = 5"
# R(3,3) = 6: on six vertices you cannot avoid both a triangle and an independent set of three,
# and on five there is exactly one graph that does - the pentagon.
assert_query "Ramsey R(3,3) = 6" \
    "SELECT countIf(n = 5) = 1 AND countIf(n = 6) = 0 FROM \`$DB\`.small_graphs
     WHERE n IN (5, 6) AND max_clique < 3 AND max_independent_set < 3"
# K_n and its complement are the extremes of the automorphism count.
assert_query "the complete and empty graphs have n! automorphisms" \
    "SELECT count() = 21 FROM \`$DB\`.small_graphs
     WHERE automorphisms = toUInt32(factorial(n)) AND (edges = 0 OR edges = intDiv(n * (n - 1), 2))"

assert_query "the census goes to n = 30 and its biggest number has 99 digits" \
    "SELECT max(n) = 30 AND max(length(all_graphs)) = 99 AND count() = 4555
     FROM \`$DB\`.small_graph_counts"
assert_query "the ledger agrees with itself for all eleven sizes" \
    "SELECT count() = 11 FROM \`$DB\`.small_graph_files FINAL WHERE graphs = expected"

monitor_finish

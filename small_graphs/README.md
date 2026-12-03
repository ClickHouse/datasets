# Small graphs — every graph on up to eleven vertices, all 1,031,291,298 of them

Not a sample. Every simple undirected graph with at most eleven vertices, exactly once each: no
two rows are the same graph drawn differently, and none is missing. A billion rows that are a
complete mathematical object rather than a collection of observations.

Eleven is where it stops being possible. Twelve vertices is 165 billion graphs, thirteen is 50
trillion, and thirty is a number with ninety-nine digits. The counts for those are in
here too — they can be computed without being written down — but the graphs themselves end at
eleven.

- Source: **nauty** by [Brendan McKay and Adolfo Piperno](https://pallini.di.uniroma1.it/) —
  `geng` generates the graphs and `countg` annotates them. The counts are checked against
  [McKay's published census](https://users.cecs.anu.edu.au/~bdm/data/graphcounts.txt)
- Coverage: n = 1 to 11, complete; the census table goes to n = 30
- Updates: none. This is a theorem, not a feed
- License: nauty is under the **Apache 2.0** license. Its output is the set of all graphs of a
  given size, which is not anybody's property

## Tables

| Table | Rows | What it is |
|---|---|---|
| `small_graphs` | 1,031,291,298 | **every graph on ≤ 11 vertices**, with seventeen invariants |
| `small_graph_counts` | 4,555 | McKay's census by (vertices, edges), to n = 30 |
| `small_graph_files` | 11 | the ledger: generated against expected, per n |

## The row

```sql
SELECT g6, edges, girth, diameter, automorphisms, orbits
FROM small_graphs
WHERE n = 10 AND regular = 1 AND max_degree = 3 AND girth = 5
```

One row. That is the Petersen graph, and asking for the three properties that characterise it
is how you find it without knowing what it looks like.

Each row carries the graph twice and seventeen things about it:

- **`code`** — the adjacency matrix as a bit set. Bit `j(j-1)/2 + i` is the edge (i, j) for
  i < j, so eleven vertices is 55 bits and the whole graph fits in a `UInt64`. That is the
  arithmetic reason this dataset stops at eleven. `bitCount(code)` is the edge count, and
  `bitTest` reconstructs the matrix — [query 9](queries/09_bit_arithmetic.sql) prints one.

  **The bits are labelled, and the labelling is canonical.** `geng` emits each graph in
  nauty's canonical form, which puts the low-degree vertices first, so a bit test asks about
  this particular drawing rather than about the graph. It gives startling answers if you
  forget: *exactly one* graph on each n has an edge between vertex 0 and vertex 1, and it is
  the complete graph. For isomorphism-invariant questions use the invariant columns.
- **`g6`** — the same graph in **graph6**, the format every tool in this field reads: n + 63 as
  one byte, then those bits six to a character, each offset by 63. Paste it into networkx,
  SageMath, igraph or nauty unchanged.
- **Degrees and structure** — `edges`, `min_degree`, `max_degree`, `components`,
  `connectivity`, `regular`, `bipartite`, `eulerian`.
- **Distances and cycles** — `radius`, `diameter` (both −1 when disconnected, where the
  distance is infinite), `girth` (0 when acyclic), `triangles`, `four_cycles`.
- **Extremal sets** — `max_clique`, `max_independent_set`.
- **Symmetry** — `automorphisms` is |Aut(G)|, the number of relabellings that leave the graph
  alone, and `orbits` is how many classes of vertices the group can move between. `orbits = 1`
  is vertex-transitive.

## The check that makes it trustworthy

Every unlabelled graph on n vertices stands for exactly `n!/|Aut(G)|` labelled ones — the
orbit-stabiliser theorem — and the labelled graphs on n vertices are all 2^C(n,2) ways of
choosing edges. So:

```sql
SELECT n, sum(intDiv(toUInt64(factorial(n)), toUInt64(automorphisms))) AS labelled,
       bitShiftLeft(toUInt64(1), intDiv(n * (n - 1), 2)) AS expected
FROM small_graphs GROUP BY n
```

must agree on every row, and does. For n = 11 that is 36,028,797,018,963,968 = 2^55, recovered
from a billion rows. One graph missing, one duplicated, or one wrong group order and the
identity breaks. The monitor runs it, along with a comparison of every (n, edges) cell against
McKay's own table.

## Generated, not downloaded, and why that is the same thing

McKay publishes the graphs as files — `graph10.g6.gz` is 31 MB, `graph11.is6.gz` is 373 MB of
incremental sparse6 — and also says on the page that if you have nauty you may as well generate
them yourself. That is what happens here, for three reasons: `geng` is the program that defined
what this list *is*, the published files are its output, and generating is both faster than the
download and checkable against the census.

It is the same list. Generating the ten-vertex graphs and sorting them gives a file identical to
McKay's published `graph10.g6` — same 12,005,168 lines, same md5. Only the order differs, since
`geng` emits them in its own search order rather than sorted.

`geng` splits its own work with `res/mod`, and the shards are an exact partition, so the eleven-
vertex case runs as sixteen independent pipelines. `countg` does the invariants. The graph6
string has to come from a second `geng` pasted alongside, because `countg` does not echo its
input — running the generator twice costs about a tenth of the total and is cheaper than
buffering a billion lines to disk.

## The sort key

`ORDER BY (n, edges, max_degree, code)`. Almost every question names a size, then a density,
then a shape; `code` at the end makes the key unique. Nothing here is a time series, so there is
nothing to order by time.

## What is not here

**Directed graphs, multigraphs, graphs with loops.** nauty generates those too — `gentourng`,
`directg`, `multig` — and they are different datasets, much larger at the same n.

**Planarity, chromatic number, Hamiltonicity.** All three are a different order of cost per
graph than everything in the table, and over a billion graphs that matters. `max_clique` is a
lower bound on the chromatic number and `n - max_independent_set` is an upper one, which is
often enough.

**Twelve vertices.** 165,091,172,592 graphs. At the 31 bytes a row this table uses that is five
terabytes before compression, and `geng` alone would take a fortnight. `small_graph_counts`
knows how many there are.

## See also

- [`oeis`](../oeis/) — the other catalogue of mathematical objects here; sequence
  [A000088](https://oeis.org/A000088) is the `all_graphs` column of `small_graph_counts`
- [`three_body`](../three_body/) — the other computed-rather-than-collected dataset in this
  collection
- [`github_events`](../github_events/), [`openalex`](../openalex/) — real graphs, with all the
  mess that implies

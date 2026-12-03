# Twitter (MPI) — a two-billion-edge follower graph, with the answers in the box

The Twitter follow graph as it stood in a 2009 crawl: **52,579,678 accounts and 1,963,263,508
directed edges**, distributed by [LDBC Graphalytics](https://ldbcouncil.org/benchmarks/graphalytics/datasets/)
as one of its two extra-large real-world graphs. An edge `source → target` means source follows
target.

It is a graph and nothing else. Vertices are LDBC's renumbering; there are no handles, no names,
no tweet text, and nothing that maps a vertex back to an account.

**Two of the upstream counts do not describe what is shipped.**

The edge file holds **1,963,263,508** edges, not the 1,963,263,821 that both the properties file
and KONECT state. The difference is exactly **313**, which is exactly KONECT's count of
self-loops: Graphalytics strips them — its own properties file says "does not contain loops" —
while still quoting KONECT's volume, which includes them. Our table has zero rows with
`source = target`, as it should.

And the vertex count is wrong by four. The dataset's own properties file and KONECT both
say 52,579,682, but the shipped vertex list holds **52,579,678** — checked against both LDBC's
Parquet rendering and the `.v` file inside their `tar.zst`, which agree. Ids run from 1 to
52,579,682 with exactly four absent: 4,055,103, 52,389,976, 52,559,537 and 52,561,222. The
tables here carry what was shipped, so `twitter_mpi_vertices` has the smaller number.

What makes it worth having over any other large graph is the third table: Graphalytics ships the
**reference output of all five of its algorithms**, so an implementation of PageRank or connected
components written in SQL can be checked against the answer rather than eyeballed.

## Tables

| Table | Rows | Description |
|---|---|---|
| `twitter_mpi_edges` | 1,963,263,508 | `source` follows `target`, sorted by `(source, target)` |
| `twitter_mpi_vertices` | 52,579,678 | the vertex list: ids 1…52,579,682, with four gaps |
| `twitter_mpi_reference` | 262,898,390 | expected output of bfs, cdlp, lcc, pr and wcc, one row per vertex each |

## Provenance

Four steps, and the citation attaches at the first:

1. **Cha, Haddadi, Benevenuto and Gummadi**, *Measuring User Influence in Twitter: The Million
   Follower Fallacy*, ICWSM 2010 — the MPI-SWS crawl, released at <http://twitter.mpi-sws.org/>.
   This is the paper to cite.
2. **[KONECT](http://konect.cc/networks/twitter_mpi/)** as `twitter_mpi`, which is where the
   reference statistics below come from.
3. **LDBC Graphalytics**, which renumbered it and computed the algorithm outputs. See Iosup et
   al., *The LDBC Graphalytics Benchmark*, [arXiv:2011.15028](https://arxiv.org/abs/2011.15028).
4. Here, loaded from LDBC's Parquet renderings for the graph and from their `tar.zst` for the
   reference outputs.

**On licensing:** neither the LDBC datasets page nor the KONECT page states an explicit license
for this graph, and we could not find one. What is being redistributed is an anonymised integer
graph — no identifiers, no content — published openly by LDBC as part of a public benchmark and
by KONECT as a research collection. That is the basis on which it is carried here. Cite the ICWSM
paper if you use it.

## Reference statistics

KONECT's figures for the same graph, useful for checking a load or a query:

| | |
|---|---|
| Vertices / edges | 52,579,682 / 1,963,263,821 — the nominal figures; what ships is 52,579,678 / 1,963,263,508, see above |
| Average degree | 74.68 |
| Maximum in-degree | 3,503,656 — **verified against this table** |
| Maximum out-degree | 779,958 — **verified against this table** |
| Self-loops | 313 in KONECT, **0 here** — Graphalytics removed them |
| Reciprocity | 0.3557 |
| Triangles | 55,428,217,664 |
| Largest connected component | 52,515,193 vertices |
| Diameter | 18 |
| Mean distance | 3.62 |

Reciprocity of 0.36 is the dataset's whole point: following is not mutual, and the paper it comes
from was about the gap between follower count and actual influence.

## Reproducing the reference outputs

The parameters are fixed by the dataset's own properties file, and matching them exactly is the
only way to get the same numbers:

| algorithm | parameters |
|---|---|
| `bfs` | source vertex **420** |
| `cdlp` | community detection by label propagation, **10 iterations** |
| `pr` | PageRank, damping **0.85**, **10 iterations** |
| `lcc`, `wcc` | none |

`bfs` marks a vertex it never reached with `inf` here; the files write the largest Int64 for it,
which a Float64 cannot hold exactly. See
[`queries/05_check_an_algorithm.sql`](queries/05_check_an_algorithm.sql) for the join that
compares your own result against theirs.

## Example queries

See [`queries/`](queries/).

# DINO10B — ten billion image descriptors, and the right answers

The largest public nearest-neighbour benchmark there is. Meta's FAIR lab ran **DINOv2 ViT-L/14**
over the Creative Commons images of YFCC100M, kept the *patch-level* descriptors rather than one
vector an image, quantised each to 1024 bytes — and published ten billion of them, with a
hundred thousand held-out queries and **exact ground truth at sixteen scales**.

That last part is what makes it a benchmark rather than a pile of vectors. Knowing the true ten
nearest neighbours of a query among ten billion candidates costs a supercomputer; it has been
paid for, and it is in here as a table you can join to.

- Source: [swannbessa.github.io/blog/dino10b](https://swannbessa.github.io/blog/dino10b/) —
  Swann Bessa, Matthijs Douze and Hervé Jégou, 26 October 2026; files at
  `dl.fbaipublicfiles.com/large_objects/dino_vitl_10B/`
- Coverage: **all fifty chunks**, 10,000,000,000 base vectors, plus the 99 M training split,
  the query set and all sixteen ground-truth files
- Updates: none. A published artefact
- Licence: derived from the **Creative Commons** subset of YFCC100M; the descriptors are
  numbers computed from those images and Meta publishes them for open download. No licence is
  stated on the files themselves

## Tables

| Table | Rows | What it is |
|---|---|---|
| `dino10b_vectors` | 10 B | **the base set** — 1024 bytes a vector, 10.3 TB |
| `dino10b_train` | 99 M | a disjoint split for training indexes |
| `dino10b_ground_truth` | 16 M | the true top ten for every query at every scale |
| `dino10b_queries` | 100 K | the held-out queries |
| `dino10b_files` | 67 | the ledger: which file, which ids |

## The subsets are prefixes

The benchmark defines sixteen scales — 100 K, 200 K, 500 K, 1 M, … 5 B, 10 B — and they are not
separate files. The n-vector subset is **`WHERE id < n`**, and `dino10b_ground_truth` has the
answers for each:

```sql
SELECT v.id, L2Distance(v.vector, q.vector) AS d
FROM dino10b_vectors AS v, dino10b_queries AS q
WHERE q.id = 0 AND v.id < 1000000
ORDER BY d LIMIT 10
```

compared against `WHERE subset = 1000000 AND query_id = 0` gives you recall@10 in one join.
[`queries/02`](queries/02_recall_against_ground_truth.sql) is exactly that, and it should come
out at 1.0 — which is the point: if the ids, the byte order or the metric were wrong, it would
not.

Because the subsets are prefixes, **`id` is positional and must be exact**. A chunk loaded at
the wrong offset would leave every published answer silently wrong, so the ledger records where
each of the fifty chunks was told to start and the monitor checks that they tile the id space
with no gap and no overlap.

## The vectors are bytes

The descriptors were byte-quantised by the authors. This is not a storage decision made here
and there is no float version to go back to: L2 on the bytes is the metric the published ground
truth was computed with, and ClickHouse's `L2Distance` and `cosineDistance` take an
`Array(UInt8)` directly.

`CODEC(NONE)` on the column. Quantised descriptors are close enough to random bytes that LZ4
returns under a percent, and paying for it on every read and every write of ten terabytes is a
bad trade. The 8-byte offset per row that `Array` carries is 80 GB on top of the 10.24 TB of
payload, which is the price of having a real array rather than a `FixedString` to decode.

## Getting it here

`aria2c` with sixteen connections, because the bucket serves one stream at 50 MB/s and sixteen
at about 400 — the difference between a week and a day. Each 200 GB chunk is downloaded,
streamed through a forty-line C converter into RowBinary, inserted, and deleted before the next
one starts, so peak disk is one chunk rather than ten terabytes.

`.bvecs` is the format the approximate-nearest-neighbour literature has used since SIFT1B: a
little-endian `int32` dimension followed by that many bytes, repeated. Every record here says
1024, so a chunk is a flat array of 1,028-byte records — which is why a chunk's vectors can be
given their global ids by counting rather than by reading anything.

The load is resumable at the file. Fifty chunks, and the ledger knows which are in.

## What it is good for

Index evaluation, obviously — this is the dataset DiskANN, IVF-PQ, ScaNN and every new method
are measured on, and ClickHouse's own vector index has a hundred thousand queries and exact
answers waiting for it here.

Less obviously: it is ten billion rows of **high-dimensional real data** rather than a
generator's output. Sampling, dimensionality reduction, clustering, quantisation error,
the distribution of distances in 1024 dimensions — all the things that are usually demonstrated
on a million rows, at a scale where the demonstration might not survive.

## What is not here

**The images.** These are descriptors; the YFCC100M photographs they came from are a separate
and much larger thing, and the mapping from vector id back to photograph is not published.

**A float version.** The quantisation is upstream.

**`code_dataset_dino.py`**, the authors' Faiss loader, which is on the bucket and is of no use
to a database.

## See also

- [`laion_400m`](../laion_400m/), [`laion_5b_100m`](../laion_5b_100m/) — CLIP embeddings of
  images with their captions; smaller, and paired with text
- [`h2o`](../h2o/), [`jsonbench`](../jsonbench/), [`textbench`](../textbench/) — the
  collection's other benchmarks
- [`commons`](../commons/) — real images with their metadata, where this has only the numbers

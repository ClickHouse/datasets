# SegCLR — what every bit of a brain looks like, as vectors

Embeddings of cell shape and ultrastructure for two pieces of cortex, one human and one mouse. At points
along the skeleton of each cell, a network trained without labels (SegCLR, by Google Research) turned the
surrounding few micrometers of the electron-microscopy volume, masked to that cell, into a vector. Points that
look alike have similar vectors, whether they are axon, dendrite, spine or glia.

- Source: [SegCLR](https://github.com/google-research/connectomics/wiki/SegCLR), buckets `h01-release` and `iarpa_microns`
- Coverage: H01 (c3 segmentation) and MICrONS minnie65 (materializations 343 and 943)
- Updates: none
- License: [CC BY 4.0](LICENSE-cc-by-4.0.txt), as the H01 and MICrONS releases they are part of. Cite Dorkenwald et al.,
  *Multi-layered maps of neuropil with segmentation-guided contrastive learning*, Nature Methods 20 (2023).

## Tables

| Table | Rows | Values | Description |
|---|---|---|---|
| `segclr_h01` | 3.9 B | 64 | human temporal cortex |
| `segclr_minnie65_v343` | 4.2 B | 64 | mouse visual cortex, the version used in the paper |
| `segclr_minnie65_v943` | 21.3 B | 128 | mouse visual cortex, a later segmentation and a wider model |
| `segclr_files` | 16,500 | | the load ledger, one row per group of source archives |

## Notes

- **Three separate spaces.** Each table comes from its own model. Distances mean something within a table, never
  between two.
- **Joining.** `segclr_h01.segment_id` is `segment_id` of [`h01_segments`](../h01/). For the mouse, `segment_id`
  is a root id, and root ids change whenever a cell is edited. The synapses of [`microns`](../microns/) are at
  materialization 1300, and about a third of the v943 segments still have the same id there. Match the rest by position.
- **Positions are nanometers**, where `h01_synapses` counts voxels of 8 × 8 × 33 nm. The mouse tables are in the
  coordinate frame of the public MICrONS release.
- **The vectors are not normalized.** Use `cosineDistance`, or divide by the norm.
- **`node_id`** has gaps: only some skeleton nodes were embedded.
- **v943 is not described by its authors.** The bucket has the files and nothing about the model; that it is 128 wide
  comes from the files themselves.
- Vectors are stored as the full `Float32` of the source.

## Drawing it

```bash
clickhouse client --database datasets --queries-file segclr/queries/04_a_neuron_colored_by_its_looks.sql > neuron.png
```

![a human neuron colored by its embeddings](images/neuron.png)

A pyramidal cell of the human cortex, colored by three of its 64 embedding values and nothing else. The network was never told what
an axon is, and the axon comes out cyan and the dendrites red. The synapses agree: the cell is cyan at 99% of those its axon makes, and at
7% of those its dendrites receive.

## What is not here

- The embeddings averaged over 10 and 25 µm of skeleton, which are derived from these.
- The older releases these replaced: H01 of March 2022, and minnie65 at materialization 117.
- The predicted cell types and compartments, which are published only as Neuroglancer layers.

## Example queries

See [`queries/`](queries/).

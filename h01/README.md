# H01 — a fragment of human brain: every cell, every synapse, and every contact between them

A cubic millimeter of temporal cortex from a surgery, imaged by the Lichtman lab at Harvard and
reconstructed by Google Research: some 50,000 cells and 166 million synapses, across all six cortical layers.

- Source: [h01-release.storage.googleapis.com](https://h01-release.storage.googleapis.com/data.html), bucket `h01-release`
- Coverage: one sample; the c3 segmentation of 2021 and the objects of the c2 agglomeration
- Updates: none
- License: [CC BY 4.0](LICENSE-cc-by-4.0.txt). Cite Shapson-Coe et al., *A petavoxel fragment of human
  cerebral cortex reconstructed at nanoscale resolution*, Science 384 (2024).

## Tables

| Table | Rows | Description |
|---|---|---|
| `h01_synapses` | 166 M | every synapse: the two segments, their compartments, position, type, confidence |
| `h01_somas` | 49 K | every cell body, with its type and cortical layer |
| `h01_segments` | 777 M | what each c3 segment is made of, and its synapses in and out |
| `h01_objects` | ~3.6 B | every c2 object: size, bounding box, and the objects it touches |
| `h01_files` | 201 | the load ledger of `h01_objects` |

## Notes

- **Two segmentations.** Segment ids of `h01_synapses` and `h01_segments` are c3 (cautious, more fragments); those
  of `h01_objects` are c2 (more merges). `h01_somas` has both for every cell and is the bridge.
- **Positions are voxels** of 8 × 8 × 33 nm: half the resolution of the images in x and y. The files do not say so; at 8 nm
  the synapses fall on the skeletons of their segments, at 4 nm none do.
- **Little of it is proofread**: 104 cells were, and `proofread_segment_id` marks them. An axon that leaves a
  cell body is usually cut off early, so most outgoing synapses belong to fragments without a cell.
- **`type` is 1 for inhibitory and 2 for excitatory.** The files do not say so; it was worked out here: type 2
  per cell correlates 0.99 with the source's own excitatory counts, and type 1 dominates on somas and axon
  initial segments, where inhibitory synapses sit. The totals still differ: `h01_segments` counts 109 M
  excitatory and 41 M inhibitory, `h01_synapses` has 98 M and 68 M. Do not mix the two in one ratio.
- **`neighbors` and `contacts`** in `h01_objects` are parallel arrays; neighbor 0 is the background.

## Drawing it

```bash
clickhouse client --database datasets --queries-file h01/queries/03_the_layers_of_the_cortex.sql > layers.png
clickhouse client --database datasets --queries-file h01/queries/04_every_synapse.sql            > synapses.png
```

![the cell bodies of the human cortex, by type](images/layers.png)

The 49,379 cell bodies: pyramidal cells orange, other spiny cells yellow, interneurons blue, and the glia in small dots,
oligodendrocytes violet, astrocytes green. The surface of the brain is at the upper right and the white matter at the lower
left. The layers are not drawn, they are where the cells are.

![all synapses, excitatory and inhibitory](images/synapses.png)

All 166 million synapses, excitatory orange and inhibitory blue. Cell bodies and blood vessels are the dark gaps. The straight
vertical edges on the right are a seam of the processing, where 15 to 25% fewer synapses were found, and not anatomy.

## What is not here

The images and voxel segmentations (petabytes), and the meshes and skeletons. The SegCLR embeddings are in [`segclr`](../segclr/).

## Example queries

See [`queries/`](queries/).

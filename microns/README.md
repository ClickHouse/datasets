# MICrONS — a cubic millimeter of mouse visual cortex: 337 million synapses, and what the neurons saw

The IARPA MICrONS project recorded the activity of a mouse's visual cortex while it watched videos, then cut
the same tissue into slices, imaged them with electron microscopes and reconstructed every cell and synapse.
These are its tables: the synapses, the connection graph, the cells, their skeletons, and the recorded neurons
with their responses.

- Source: [microns-explorer.org](https://www.microns-explorer.org/cortical-mm3), from the public
  `bossdb-open-data` bucket; the layer 2/3 volume from [Zenodo](https://zenodo.org/records/7510511)
- Coverage: one mouse (minnie65), CAVE materialization v1300 (January 2025); three smaller volumes
- Updates: none
- License: [CC BY 4.0](LICENSE-cc-by-4.0.txt). Cite The MICrONS Consortium, *Functional connectomics spanning
  multiple areas of mouse visual cortex*, Nature 640, 435–447 (2025), and link to microns-explorer.org. For
  the digital twin also cite Wang et al. and Ding et al. in the same issue; for layer 2/3, Turner et al., Cell 2022.

## Tables

| Table | Rows | Description |
|---|---|---|
| `microns_synapses` | 337 M | every synapse: the two cells, position, cleft size |
| `microns_connections` | 303 M | one row per connected pair, with the nucleus of each side |
| `microns_nuclei` | 144 K | every nucleus, with cell type predictions |
| `microns_units` | 104 K | the neurons recorded in vivo: position, tuning, model fit, 512 readout weights |
| `microns_unit_responses` | 104 K | the digital twin's response of each unit to 75,000 video frames |
| `microns_stimulus` | 75 K | those frames, 256 × 144 gray pixels |
| `microns_coregistration` | 200 | which recorded unit is which reconstructed cell |
| `microns_skeletons` | 77 K | one row per skeletonized neuron: compartment lengths, proofreading status |
| `microns_skeleton_nodes` | 136 M | the skeletons themselves, as SWC nodes |
| `microns_volume_synapses` | 140 M | synapses of the layer 2/3, basil and interneuron volumes |

## Notes

- **Root ids change, nucleus ids do not.** Proofreading gives a cell a new root id at every edit. The synapses
  and connections are at v1300, the skeletons at v661, the nuclei and matches at v117: join
  through `nucleus_id`, or a supervoxel id, never through root ids of different versions.
- **Most segments are fragments.** Only pairs with both `pre_nucleus_id` and `post_nucleus_id` above zero are
  connections between whole cells, and an axon that nobody proofread is usually incomplete.
- **`microns_connections` has no self-connections**: the source leaves out the 4.8 M synapses whose two sides
  are the same segment, which `microns_synapses` has.
- **10 of the 200 matches in `microns_coregistration`** are to units that the digital twin export
  does not include, so they find no row in `microns_units`.
- **Positions are voxels** of 4 × 4 × 40 nm in the synapse and nucleus tables, and micrometers in the
  skeleton nodes. y grows with cortical depth.
- **Synapses are sorted by the presynaptic cell**, with a projection sorted by the postsynaptic one, so
  both `WHERE pre_root_id =` and `WHERE post_root_id =` are fast.

## Drawing it

```bash
clickhouse client --database datasets --queries-file microns/queries/05_sixty_neurons.sql > neurons.png
```

![sixty neurons of the mouse visual cortex](images/neurons.png)

Sixty neurons picked at random from those with over 5 mm of branches, 1.3 mm across, the surface of the brain at the top.
Query 04 draws a frame of the video the mouse was watching.

## What is not here

- The electron microscopy images and the voxel segmentation, which are petabyte-scale volumes.
- The annotation tables released after v1300 (up to v1926, September 2026), which are served only by
  the CAVE API to a signed-in account.
- The raw two-photon recordings, the older v1 digital twin export, and the
  node and edge tables of Ding et al., which are Python pickles.
- The older exports of the same synapses (v117, v661, v1078, v1181).

The SegCLR embeddings are in [`segclr`](../segclr/).

## Example queries

See [`queries/`](queries/).

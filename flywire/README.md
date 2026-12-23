# FlyWire — the whole brain of a fruit fly: 139,000 neurons and 130 million synapses

The first complete wiring diagram of an adult animal's brain that can walk, fly and see: a female *Drosophila
melanogaster*, segmented automatically and proofread by hundreds of scientists and volunteers.

- Source: Zenodo records [10676866](https://zenodo.org/records/10676866) (connectivity),
  [23037340](https://zenodo.org/records/23037340) (annotations 3.2.0) and
  [10877326](https://zenodo.org/records/10877326) (skeletons)
- Coverage: one brain (FAFB), materialization 783
- Updates: none
- License: [CC BY 4.0](LICENSE-cc-by-4.0.txt). Cite Dorkenwald et al. and Schlegel et al., Nature 634 (2024);
  for the annotations also Berg et al. (2026), Tastekin et al. (2026) and Matsliah et al. (2024);
  for the synapses Buhmann et al. (2021) and Heinrich et al. (2018), for the transmitters Eckstein et al. (2024).

## Tables

| Table | Rows | Description |
|---|---|---|
| `flywire_neurons` | 140 K | every neuron and annotated glial cell: class, type, hemilineage, transmitter, side |
| `flywire_connections` | 16.8 M | synapses between proofread neurons by pair and brain region |
| `flywire_synapses` | 130 M | every synapse: the two neurons, positions, scores, transmitter probabilities |
| `flywire_skeleton_nodes` | 268 M | the neurons' skeletons, a tree of points each |

## Notes

- **`flywire_synapses` includes fragments**: not every root id in it is a proofread neuron. Use
  `flywire_connections` for neuron-to-neuron questions, or filter on `flywire_neurons.proofread`.
- **Positions** are nanometers in the synapses and skeletons, and voxels of 4 × 4 × 40 nm in `flywire_neurons`.
- **Empty strings are unknown** annotations.
- **14 of the 139,255 proofread neurons have no annotation**, so `proofread` marks 139,241 rows.
- The male brain is in [`flyem`](../flyem/), whose `flywire_type` names the matching types here.

## Drawing it

```bash
clickhouse client --database datasets --queries-file flywire/queries/04_the_whole_brain.sql     > brain.png
clickhouse client --database datasets --queries-file flywire/queries/05_the_biggest_neurons.sql > neurons.png
clickhouse client --database datasets --queries-file flywire/queries/03_draw_a_neuron.sql       > ct1.png
```

![the whole fly brain by kind of neuron](images/brain.png)

All 268 million skeleton points: optic lobes blue, central brain orange, sensory neurons green, the links between eyes and brain
magenta, and the links to the body yellow.

![the 120 biggest neurons of the central brain](images/neurons.png)

The 120 biggest neurons outside the optic lobes, each in its own color. A solid patch is one cell.

![the two CT1 neurons](images/ct1.png)

The pair of neurons called CT1, colored by depth. Any other `cell_type` can be drawn the same way.

## What is not here

The per-neuropil counts, which are sums over `flywire_synapses`; the NBLAST score matrices; the images
and the segmentation; and the tables of Codex, which state no license.

## Example queries

See [`queries/`](queries/).

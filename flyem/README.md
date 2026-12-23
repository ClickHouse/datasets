# FlyEM — three fruit fly connectomes from Janelia: a whole male nervous system, a nerve cord and half a brain

Janelia's FlyEM team and its partners reconstructed the **male CNS** (brain and nerve cord of one male fly,
2025–26), **MANC** (the nerve cord of another male) and the **hemibrain** (the central brain of a female, 2020).

- Source: the release buckets of [male CNS](https://male-cns.janelia.org/download/) (v1.0.1, 2026-12-18),
  [MANC](https://www.janelia.org/project-team/flyem/manc-connectome) (v1.2) and
  [hemibrain](https://www.janelia.org/project-team/flyem/hemibrain) (v1.2)
- Updates: none; a new version is loaded by hand
- License: [CC BY 4.0](LICENSE-cc-by-4.0.txt); the project pages say "licensed under CC-BY". Cite Berg et al.
  for the male CNS, Takemura et al. (2024) for MANC, and Scheffer et al., eLife (2020) for the hemibrain.

## Tables

| Table | Rows | Description |
|---|---|---|
| `flyem_malecns_neurons` | 212 K | annotated bodies: type, class, transmitter, matches in the other connectomes |
| `flyem_malecns_bodies` | 88 M | every segment with a synapse, and its counts |
| `flyem_malecns_connections` | 152 M | the complete connection graph |
| `flyem_malecns_synapses` | 312 M | every pair of a presynaptic and a postsynaptic site |
| `flyem_malecns_synapse_points` | 357 M | every site, with its region, column and layer |
| `flyem_malecns_tbars` | 46 M | transmitter probabilities of every presynaptic site (v1.0) |
| `flyem_manc_neurons` | 102 K | neurons of the nerve cord |
| `flyem_manc_synapses` | 87 M | its synapses, at any confidence |
| `flyem_hemibrain_neurons` | 94 K | traced neurons |
| `flyem_hemibrain_synapses` | 64 M | its synapses, with the bodies and types of both sides |
| `flyem_hemibrain_tbars` | 9.5 M | transmitter probabilities |
| `flyem_hemibrain_mitochondria` | 6 M | mitochondria: size, shape, neuron |
| `flyem_hemibrain_contacts` | 10.7 M | where traced neurons touch |

## Notes

- **Positions are voxels** of 8 nm.
- **A body is a neuron only if it is in the `_neurons` table**: most of the rest are fragments.
- **MANC has no confidence threshold**: filter `conf_post >= 0.5` to compare it with the male CNS.
- **The male CNS transmitters are of v1.0**: v1.0.1 changed bodies and did not republish them, so join
  `flyem_malecns_tbars` to `flyem_malecns_synapse_points` by `point_id` for the current body.
- **Cell types connect the datasets**: `flywire_type`, `hemibrain_type`, `manc_type` and `manc_body`.
- The hemibrain synapses are published as pairs of packed positions; the bodies were joined in here.

## Drawing it

```bash
clickhouse client --database datasets --queries-file flyem/queries/04_transmitters_of_the_nervous_system.sql > transmitters.png
clickhouse client --database datasets --queries-file flyem/queries/05_where_the_sexes_differ.sql             > sexes.png
```

![the male fly nervous system by transmitter](images/transmitters.png)

The brain on the left, the nerve cord on the right. Acetylcholine is red, glutamate green, GABA blue, histamine cyan, and dopamine,
serotonin and octopamine magenta. The magenta mushroom bodies are a mistake of the prediction: the cells there are predicted as dopamine
and use acetylcholine, as `consensus_nt` says.

![synapses of male-specific and dimorphic neurons](images/sexes.png)

Red are the synapses of neurons that only males have, blue those of neurons that differ between the sexes.

## What is not here

Images, segmentations, meshes and skeletons; the NBLAST matrices; and the files that are subsets of the ones
loaded (`significant-only`, `traced-only`).

## Example queries

See [`queries/`](queries/).

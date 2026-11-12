# Three-body — every known periodic solution, and all of them integrated

Newton could not solve it. Euler and Lagrange found five solutions between them, and for the
next two hundred years that was the list. Poincaré proved in 1890 that there is no general
solution to find, which is where chaos theory starts. The figure-eight — three equal masses
chasing each other round a single closed curve — was found numerically by Cris Moore in 1993
and proved to exist by Chenciner and Montgomery in 2000. Šuvakov and Dmitrašinović found
thirteen more in 2013.

Then Liao's group at Shanghai Jiao Tong put a supercomputer on it. This is the result:
**148,137 periodic orbits**, each one a set of three masses and an initial state that returns
exactly to itself after a time T, and each one integrated here over its period so that you can
plot it.

- Source: [sjtu-liao/three-body](https://github.com/sjtu-liao/three-body) — the supplementary
  data of six papers, 2017 to 2025
- Coverage: **every periodic orbit the group has published**, planar and three-dimensional,
  equal and unequal masses, with free group words, stability and 4,720 of their own plots
- Updates: none scheduled. New orbits arrive when a paper does
- Licence: **none stated**. See [On the licence](#on-the-licence)

## Tables

| Table | Rows | What it is |
|---|---|---|
| `three_body_orbits` | 148,137 | one row an orbit: masses, initial state, period, stability, topology |
| `three_body_trajectories` | 455,521,275 | **every orbit integrated over one period**, 1,025 samples, three bodies |
| `three_body_pictures` | 4,720 | the plots the authors published, as PNG |
| `three_body_files` | 6 | the ledger: which paper's data, at which revision |

Everything joins on `orbit_id`.

## The six catalogues

| `family` | Orbits | Stable | What makes it different | Paper |
|---|---|---|---|---|
| `equal_mass_planar` | 695 | — | m₁ = m₂ = m₃ = 1; includes the figure-eight | [Li & Liao 2017](https://arxiv.org/abs/1705.00527) |
| `unequal_mass_planar` | 1,349 | — | m₁ = m₂ = 1, m₃ from 0.5 to 10 | [Li, Jing & Liao 2018](https://arxiv.org/abs/1709.04775) |
| `free_fall` | 316 | — | **every body starts at rest** | [Li & Liao 2019](https://arxiv.org/abs/1805.07980) |
| `non_hierarchical` | 135,445 | 13,315 | arbitrarily unequal masses, found by continuation | [Li, Li & Liao 2021](https://arxiv.org/abs/2007.10184) |
| `three_d` | 10,059 | 1,996 | **not planar** | [Li & Liao 2025](https://arxiv.org/abs/2508.08568) |
| `piano_trio` | 273 | 97 | 3-D, two bodies on one closed curve and the third on another | [Li & Liao 2025](https://arxiv.org/abs/2508.08568) |

"Stable" means linearly stable: the monodromy matrix has no eigenvalue outside the unit circle,
so a small nudge does not grow exponentially. It is published for the three newest catalogues
only. Almost all known periodic orbits are unstable, which is why the 13,315 mattered enough to
be the title of a paper.

## The eighteen numbers

Each source catalogue states its initial conditions as two or three free parameters plus a
convention written in prose in the header of its own file. They are all different:

| Family | Positions | Velocities |
|---|---|---|
| `equal_mass_planar` | (−1,0), (1,0), (0,0) | (v₁,v₂), (v₁,v₂), (−2v₁,−2v₂) |
| `unequal_mass_planar` | (−1,0), (1,0), (0,0) | (v₁,v₂), (v₁,v₂), (−2v₁/m₃, −2v₂/m₃) |
| `free_fall` | (−½,0), (½,0), (x,y) | all zero |
| `non_hierarchical` | (x₁,0), (1,0), (0,0) | (0,v₁), (0,v₂), (0, −(m₁v₁+m₂v₂)/m₃) |
| `three_d`, `piano_trio` | (−1,0,0), (1,0,0), (0,0,z₀) | (vₓ,v_y,v_z), (vₓ,v_y,−v_z), (−2vₓ/m₃, −2v_y/m₃, 0) |

Carrying the free parameters would mean reading six papers before you could integrate anything,
so all six conventions are resolved here into the same eighteen columns, `x1` through `vz3`.
G = 1 throughout, as in every one of the papers, so the unit of time is set by the masses and
the lengths rather than being seconds.

Every family is constructed with **zero total momentum**. Angular momentum is more
interesting, and it is not the same story for all six:

- `equal_mass_planar`, `unequal_mass_planar` and `free_fall` have **L = 0 exactly**. Their
  papers say so; the search was restricted to that slice.
- `non_hierarchical` does **not**. Body 1 starts at (x₁, 0) with its velocity along y, so
  L_z = m₁x₁v₁ + m₂v₂, and it is nonzero for 135,144 of the 135,445 orbits. Small — never more
  than 0.041 — but there.
- `three_d` and `piano_trio` have **L_z = 0 and L_x, L_y ≠ 0**, which follows from bodies 1 and
  2 mirroring each other in z.

The monitor checks all three cases separately, because which components vanish for which family
is a much sharper test of whether the conventions were read correctly than "momentum is
conserved" on its own.

## Free group words, which is how a catalogue of orbits is organised

Take the shape sphere: the two-dimensional surface whose points are the *shapes* of a triangle,
with size and orientation divided out. The three two-body collisions are three punctures in it,
and a collisionless periodic orbit is a closed curve in a thrice-punctured sphere — which is to
say an element of the free group on two generators. `BabA` is the figure-eight.

That makes the classification sharp. Two orbits with the same word are the same orbit
continuously deformed; a new word is a new solution. `word_length` is the length of the reduced
word, and it is a decent measure of how complicated an orbit is: more loops around the collision
points takes longer, so it tracks the period.

The 3-D families are classified differently — `topological_sequence` records which body crosses
which plane, in order, and `reduced_topological_sequence` is its periodic reduction, which is
why `(12)^2` turns up so often.

## The trajectories

`three_body_trajectories` is this dataset's own work and not something the authors published:
each orbit integrated from its initial condition over exactly one period, sampled at 1,025
equally spaced times, three bodies a sample. 455 million points.

**The time is not stored** — it is `step * period / 1024`, with `period` from
`three_body_orbits`. Repeating a multiplication 455 million times would have cost four
gigabytes.

Dormand–Prince 5(4) with adaptive steps, relative tolerance 1e-12, nothing softened: these
orbits are collisionless by construction and the step controller is what handles the close
approaches. The whole catalogue is about nine minutes of one core, which is the reason the
integrator is forty lines of C rather than a call to scipy.

## How well did it work, and whose fault is it when it did not

Two honest measurements per orbit rather than a claim:

- **`energy_drift`** — the largest relative change in the total energy over the period. 139,132
  orbits (94%) stay under 1e-9, 8,602 more under 1e-6, 399 under 1e-3.
- **`return_error`** — how far the state at t = T is from the state at t = 0. For an orbit that
  really is periodic this should be zero. 145,574 (98%) come back to within 1e-6.

An orbit whose energy moves by more than 1e-6 is integrated again at 1e-14 and then at 1e-16,
and the attempt with the smallest drift is kept; `integration_rtol` says which one that was.
It is worth doing — 67 orbits end up on a retry, and one of them comes back from a relative
energy drift of 7×10⁷ to 4×10⁻³.

**One orbit still diverges.** `II.C-300` of the equal-mass family, period 198.7, comes apart at
every tolerance tried: its energy moves by a factor of 10⁶ and it ends 141,412 away from where
it started. Ten printed digits of initial condition are not enough to carry a chaotic orbit
through two hundred time units past a close approach, and no amount of care with the arithmetic
fixes that. It is left in, with the measurement that says so; `WHERE energy_drift < 1e-6` is
the filter if you want only the trustworthy ones, and it keeps 147,734 of the 148,137.

Where `return_error` is large and `energy_drift` is not, **the integration was fine and the
published initial condition ran out of digits**. Most of these orbits are linearly unstable, so
an error in the tenth decimal place is amplified by the Lyapunov factor over one period, and
the older catalogues print ten digits. The worst offenders are all long-period unstable orbits
from the unequal-mass family, where T ≈ 130 leaves a lot of time to amplify. Tightening the
tolerance does not help and sometimes makes `return_error` worse, which is the signature of the
error being in the data rather than the arithmetic.

## The pictures

4,720 PNGs, two for each of the 2,360 orbits of the three older catalogues: the path in real
space, and the same orbit drawn on the shape sphere, where you can read the free group word off
by eye. The 135,445 non-hierarchical orbits and the 10,059 three-dimensional ones were never
plotted — [`queries/06_render_an_orbit.sql`](queries/06_render_an_orbit.sql) draws those from
the trajectory table instead, with `FORMAT PNG`.

**401 of the shape-sphere links in the source are broken.** Every orbit with m₃ = 0.75 in the
unequal-mass table links to `sphere_*-0.8-*.png`, which does not exist, while the real-space
link beside it correctly says 0.75. The file names on disk follow one rule without exception —
`sphere_` in front of the real-space name — so the name is derived rather than followed, and
nothing is lost. Following the links would have dropped a third of that family's shape spheres.

## What is not here

**The machine-learning roadmap.** `roadmap/` in the source holds the training data and two
trained Keras models from the 2022 paper on predicting orbits with an artificial neural network.
The data is in a different parameterisation from everything above and the models are 84 MB of
HDF5 weights; neither belongs in a table of orbits.

**Šuvakov and Dmitrašinović's gallery.** Their thirteen 2013 orbits are the ones that restarted
the search, and their site at `three-body.ipb.ac.rs` returns 500. Eleven of the thirteen are
inside `equal_mass_planar` anyway, which supersedes them.

**The movies.** The group publishes animations at `numericaltank.sjtu.edu.cn`; the trajectory
table is the same information in a form you can compute with.

## On the licence

The repository carries **no licence file**. What it contains is the supplementary data of six
peer-reviewed papers — initial conditions, periods and stability flags — published by the
authors on GitHub for exactly this purpose and cited as such throughout the literature.

Measurements and computed numbers are not an authored work in the way prose is, and nothing
here has been altered. It is included on the same reasoning this collection applies elsewhere:
the data is deliberately public, it is the established record in its field, and no licence was
offered that could be passed on. The pictures are a closer call than the numbers, being plots
the authors drew; they are reproduced unmodified and attributed, and `three_body_files` names
the revision they came from. Cite the papers in the table above.

## See also

- [`jpl_horizons`](../jpl_horizons/) — the real solar system's n-body problem, integrated by JPL
  and sampled; where these orbits are exact and imaginary, those are approximate and true
- [`jpl_sbdb`](../jpl_sbdb/) — the orbital elements of every known asteroid and comet
- [`gaia`](../gaia/) — a billion real stars, many of them in triples
- [`oeis`](../oeis/) — the other catalogue of mathematical objects in this collection

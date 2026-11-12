-- Every published periodic solution of the three-body problem, from six catalogues, with the
-- initial conditions resolved into the same eighteen numbers.
--
-- A periodic orbit is a solution that comes back exactly to where it started: three masses, a
-- choice of starting positions and velocities, and a time T after which the configuration
-- repeats forever. Newton could not find them, Euler and Lagrange found five, and until 1993
-- that was essentially the list. These are the 148,137 known in 2022.
--
--     SELECT orbit, period, stability FROM datasets.three_body_orbits
--     WHERE family = 'non_hierarchical' AND stability = 'S' ORDER BY period LIMIT 10
--
-- Each source catalogue states its initial conditions as two or three free parameters plus a
-- convention written in prose in its header - "initial positions (-1,0), (1,0), (0,0), initial
-- velocities (v1,v2), (v1,v2), (-2v1,-2v2)" - and every catalogue's convention is different.
-- Keeping the free parameters would mean reading six papers before you could integrate
-- anything, so all six are resolved here into x1..vz3. The original parameters are still
-- recoverable from them, and the convention of each family is in the README.
--
-- G = 1 throughout, which is the convention of all six papers. The unit of time is therefore
-- set by the masses and the lengths and is not seconds.
ATTACH TABLE datasets.three_body_orbits UUID 'ea9fc97e-1c50-5244-9cc1-58d8b188ae8a'
(
    orbit_id UInt32,                        -- joins to three_body_trajectories and _pictures
    family LowCardinality(String),          -- which catalogue, and therefore which paper
    orbit String,                           -- the catalogue's own name: 'I.A-1', 'Fa_1', 'O1(0.1)'
    class LowCardinality(String),           -- 'I.A', 'II.C' - the Montgomery topological class
    number UInt32,                          -- the index within the class

    dimension UInt8,                        -- 2 for the planar families, 3 for the other two
    m1 Float64,
    m2 Float64,
    m3 Float64,

    -- The initial state. Bodies 1, 2, 3; positions then velocities.
    x1 Float64, y1 Float64, z1 Float64,
    x2 Float64, y2 Float64, z2 Float64,
    x3 Float64, y3 Float64, z3 Float64,
    vx1 Float64, vy1 Float64, vz1 Float64,
    vx2 Float64, vy2 Float64, vz2 Float64,
    vx3 Float64, vy3 Float64, vz3 Float64,

    period Float64,                         -- T, in the paper's units
    -- T* = T|E|^(3/2), which is what makes periods comparable between orbits of different
    -- size: the equations are invariant under a rescaling that changes T and E together.
    -- Published for the 2,360 orbits of the three oldest catalogues; NULL for the rest, where
    -- `period * pow(abs(energy), 1.5)` computes it.
    scaled_period Nullable(Float64),
    energy Float64,                         -- kinetic plus potential, computed here, G = 1
    lx Float64,                             -- total angular momentum; zero in the planar
    ly Float64,                             -- families by construction, and the reason the
    lz Float64,                             -- shape-sphere picture is two-dimensional

    -- The topology of the orbit, which is how these catalogues are organised. Project the
    -- motion onto the shape sphere, mark the three two-body collision points, and the orbit
    -- becomes a closed loop in a thrice-punctured sphere - that is, a word in the free group
    -- on two generators. 'BabA' is the figure-eight. Two orbits with the same word are the
    -- same orbit deformed; a new word is a new discovery.
    free_group_word String,
    word_length Nullable(UInt32),           -- Lf, the published reduced length
    -- The 3-D orbits are classified by a different invariant: the sequence of which body
    -- crosses which plane, and its reduction.
    topological_sequence String,
    reduced_topological_sequence String,

    -- Linear stability, from the eigenvalues of the monodromy matrix: 'S' survives a small
    -- perturbation, 'U' does not. Published for the three newest catalogues only.
    stability LowCardinality(String),

    picture String,                         -- file name in three_body_pictures, or empty
    sphere_picture String,

    -- What one period of integration did, from three_body_trajectories. Both are honest
    -- measurements rather than claims: energy_drift is how far the conserved quantity moved,
    -- and return_error is how far the state at t = T is from the state at t = 0. A large
    -- return_error usually means the published initial condition ran out of digits - these
    -- orbits are mostly linearly unstable, so ten printed digits do not survive one period.
    energy_drift Float64,
    return_error Float64,
    integration_steps UInt32,
    -- The tolerance the kept attempt ran at. 1e-12 for 148,070 orbits; the ones whose energy
    -- moved by more than 1e-6 at that tolerance were retried at 1e-14 and then 1e-16, and the
    -- attempt with the smallest drift was kept - 57 ended up at 1e-14 and 10 at 1e-16.
    integration_rtol Float64,

    source_file LowCardinality(String)
)
ENGINE = ReplacingMergeTree
ORDER BY (family, orbit_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;

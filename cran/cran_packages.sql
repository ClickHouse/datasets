-- One row per package currently on CRAN, straight from `src/contrib/PACKAGES` - the index CRAN
-- publishes for R's own installer, and therefore the authoritative list of what exists today.
--
-- Current only. CRAN keeps every superseded version under `src/contrib/Archive/`, and this is
-- not that: one row per package, the version R would install this morning. `published` is when
-- that version went up, so the table is a snapshot with dates in it rather than a history.
--
-- `license` is the declared string and nothing more. CRAN requires a licence and checks it
-- against a list of known ones, but the field is prose - "GPL-2 | GPL-3", "MIT + file LICENSE",
-- "Apache License (>= 2)" - and anything that wants to reason about it has to parse it.
--
-- The dependency fields keep their version constraints: `Imports: rlang (>= 1.1.0)` arrives as
-- the array element `rlang (>= 1.1.0)`, not as `rlang`. Splitting them would throw away the
-- constraint, and the constraint is most of what makes the field interesting.
ATTACH TABLE datasets.cran_packages UUID 'f1e6adb9-2fcb-5ab1-8024-c0f91177e17e'
(
    package LowCardinality(String),
    version String,
    published DateTime,
    license String,
    needs_compilation UInt8,
    priority LowCardinality(String),
    depends Array(String),
    imports Array(String),
    suggests Array(String),
    linking_to Array(String),
    enhances Array(String),
    md5sum String,
    -- Filled in after the sources are read, so the three tables can be checked against each
    -- other: a package whose tarball never arrived has zero here and the monitor says so.
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY package
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

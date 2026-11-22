-- One row per Perl distribution currently indexed on CPAN, derived from
-- `modules/02packages.details.txt.gz` - the file every CPAN client reads to decide what to
-- install, and therefore the authoritative list of what the network currently offers.
--
-- Distributions, not modules. `Dist::Zilla` is one distribution containing dozens of modules,
-- and the index is keyed the other way round: a line per *module*, each naming the archive it
-- came from. Collapsing that gives 44,619 archives, and `modules` keeps the names the index
-- attributed to each one - which is how you find a distribution when all you know is a module.
--
-- `author` is the PAUSE id, taken from the archive's path. CPAN stores everything under
-- `authors/id/<first letter>/<first two>/<PAUSE id>/`, so the uploader is part of the address
-- of every file - the one durable piece of provenance the network has.
--
-- The index names ONE archive per module, which is the newest the author has uploaded. So this
-- is current CPAN, not BackPAN: no superseded releases, and 44,437 of the 44,619 archives parse
-- into a clean (distribution, version) pair. The other 182 keep the whole filename as the
-- distribution and an empty version rather than being guessed at or dropped.
ATTACH TABLE datasets.cpan_distributions UUID '1524b128-bfcd-579d-aece-5d6736b301f3'
(
    distribution String,
    version String,
    author LowCardinality(String),
    path String,
    modules Array(String),
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY (distribution, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

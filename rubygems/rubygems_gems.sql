-- One row per gem on RubyGems, at its newest live version, from the registry's compact index.
--
-- `https://index.rubygems.org/versions` is an APPEND-ONLY LOG and not a snapshot, which is the
-- thing to know before trusting any number here. It opens with a line per gem listing every
-- version that existed when it was last rebuilt, and every publication since has appended
-- another line for that gem - `rails` is on three of them. A version written with a leading `-`
-- is a yank, recorded the same way, as an addition saying the version went away. The current
-- state is the accumulation: everything ever listed, minus everything ever yanked.
--
-- `total_versions` and `yanked_versions` come out of that accumulation, so a gem with many
-- yanks is visible as such. 55 gems have had every version yanked and are absent entirely -
-- nothing of them is installable today.
--
-- Platform builds are not here. The index spells them `1.16.0-x86_64-linux` and they carry
-- precompiled binaries for one architecture; the plain version of the same gem is the one with
-- the Ruby in it.
ATTACH TABLE datasets.rubygems_gems UUID 'f9172b52-a723-529e-8717-6f111defbce7'
(
    name String,
    version String,
    total_versions UInt32,
    yanked_versions UInt32,
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

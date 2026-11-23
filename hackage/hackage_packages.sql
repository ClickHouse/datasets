-- One row per package on Hackage, at its newest preferred version, from the 01-index.
--
-- Hackage never deletes a release. Nothing here is a yank, and no version in the index is
-- missing from the archive - so unlike RubyGems there is no gem that has vanished, and unlike
-- CRAN there is no Archive/ to go looking in. What Hackage has instead is two softer kinds of
-- disapproval, and both are kept rather than silently applied:
--
--   `deprecated_versions` counts the versions a maintainer has marked not-preferred, through
--   the `preferred-versions` file. It is a Cabal version range, so it can say anything from
--   "not 0.1.1" to ">=0.5"; this is the count it excludes. The version chosen here is the
--   newest one it does NOT exclude.
--
--   `version_deprecated` is the awkward case: 12 packages have had every version deprecated.
--   The newest is taken anyway, because the tarball is still served and the code is still
--   real, and this column says the pick came from the excluded set.
--
--   `deprecated` and `in_favour_of` are the package-level list at /packages/deprecated.json -
--   1,343 packages whose maintainer points elsewhere. `in_favour_of` is often empty: plenty of
--   deprecations are "do not use this", not "use that instead".
--
-- `revisions` is a Hackage peculiarity worth knowing about. A maintainer can edit the .cabal
-- of an ALREADY PUBLISHED release - almost always to tighten or loosen a dependency bound -
-- without republishing it. The tarball never changes; the metadata does. So a release can be
-- on its 41st revision (`avers-0.0.17.1`) with the source untouched since 2016. This counts
-- the revisions of the version chosen, and the metadata columns below come from the newest.
--
-- `license` is as written, which means BSD3 and BSD-3-Clause are both present and are the same
-- licence: Cabal moved from its own names to SPDX in 2017 and old packages were not rewritten.
ATTACH TABLE datasets.hackage_packages UUID '919542ad-f8ca-56dc-8f74-70ca61764219'
(
    name String,
    version String,
    total_versions UInt32,
    deprecated_versions UInt32,
    version_deprecated UInt8,
    revisions UInt32,
    deprecated UInt8,
    in_favour_of Array(String),
    synopsis String,
    license LowCardinality(String),
    author String,
    maintainer String,
    category String,
    homepage String,
    files UInt32,
    text_files UInt32,
    lines UInt64,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;

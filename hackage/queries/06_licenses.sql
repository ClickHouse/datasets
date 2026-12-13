-- What Hackage is licensed under, and the migration that is still half-finished.
--
-- Cabal used to have its own small list of license names - `BSD3`, `GPL-3`, `PublicDomain` -
-- and in 2017 it moved to SPDX identifiers, where the same three are `BSD-3-Clause`,
-- `GPL-3.0-only` and `CC0-1.0`. Nothing rewrote the packages already published, so the archive
-- holds both spellings and will for as long as it exists. The `spdx` column below groups them.
--
-- The result is that Haskell is overwhelmingly BSD-3, which is not what people assume about a
-- language with this reputation.
WITH multiIf(
        license IN ('BSD3', 'BSD-3-Clause'), 'BSD-3-Clause',
        license IN ('BSD2', 'BSD-2-Clause'), 'BSD-2-Clause',
        license = 'MIT', 'MIT',
        startsWith(license, 'Apache'), 'Apache-2.0',
        license IN ('PublicDomain', 'CC0-1.0'), 'CC0-1.0',
        match(license, '^(L?)GPL-?3'), 'GPL-3.0',
        match(license, '^(L?)GPL-?2'), 'GPL-2.0',
        startsWith(license, 'LGPL'), 'LGPL',
        startsWith(license, 'GPL'), 'GPL (unversioned)',
        startsWith(license, 'MPL'), 'MPL-2.0',
        license IN ('', 'OtherLicense', 'UnspecifiedLicense'), 'unstated',
        license) AS spdx
SELECT spdx,
       count() AS packages,
       round(100 * packages / (SELECT count() FROM hackage_packages), 1) AS pct,
       sum(lines) AS total_lines,
       arrayStringConcat(arraySlice(arraySort(groupUniqArray(license)), 1, 4), ', ') AS spellings
FROM hackage_packages
GROUP BY spdx
ORDER BY packages DESC
LIMIT 1000;

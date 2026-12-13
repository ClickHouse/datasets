-- The packages whose metadata was rewritten most after release.
--
-- Hackage lets a maintainer edit the .cabal file of an already-published version without
-- republishing it. The tarball is immutable; the dependency bounds are not. It exists because
-- a library that declared `< 1.5` keeps building forever even after 1.5 turns out to be fine,
-- and somebody has to go back and say so.
--
-- So `revisions` is a record of how much argument a release caused. A package on its fortieth
-- revision has source that has not changed in years and bounds that have been renegotiated
-- forty times - usually a widely depended-on library being dragged along by each new GHC.
--
-- Note that `revisions` counts the revisions of the one version this dataset carries, not of
-- every version the package has ever had.
SELECT name,
       version,
       revisions,
       total_versions,
       lines,
       substring(synopsis, 1, 60) AS synopsis
FROM hackage_packages
WHERE revisions > 1
ORDER BY revisions DESC, name
LIMIT 1000;

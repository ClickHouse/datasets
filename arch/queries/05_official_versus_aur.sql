-- The line between what Arch ships and what its users ship.
--
-- Arch's official repositories hold 15,782 packages. The AUR holds 126,002 - eight times as
-- many, maintained by nobody in particular. A package can exist in both: a `-git` variant
-- tracking upstream HEAD, a build with different options, or an older version somebody
-- pinned.
--
-- The suffix is the tell. `-git`, `-bin` and `-svn` are AUR conventions: `-git` builds from
-- upstream's repository, `-bin` repackages a vendor binary rather than compiling, `-nightly`
-- and `-beta` track prereleases. Counting them says what the AUR is actually FOR, which is
-- not "software Arch forgot" so much as "versions Arch would not ship".
SELECT flavour,
       count() AS aur_packages,
       round(avg(votes), 1) AS mean_votes,
       countIf(maintainer = '') AS orphaned,
       countIf(name IN (SELECT name FROM arch_packages)) AS also_official
FROM
(
    SELECT name, votes, maintainer,
           multiIf(endsWith(name, '-git'), '-git (upstream HEAD)',
                   endsWith(name, '-bin'), '-bin (vendor binary, not compiled)',
                   endsWith(name, '-svn') OR endsWith(name, '-hg') OR endsWith(name, '-bzr'),
                       'other VCS',
                   endsWith(name, '-nightly') OR endsWith(name, '-beta')
                       OR endsWith(name, '-dev') OR endsWith(name, '-rc'), 'prerelease',
                   match(name, '[0-9]$'), 'version-pinned',
                   'plain') AS flavour
    FROM arch_aur
)
GROUP BY flavour
ORDER BY aur_packages DESC;

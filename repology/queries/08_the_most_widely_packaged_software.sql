-- What everybody packages.
--
-- `num_families` rather than `num_repos`: a family groups repositories that share an archive,
-- so Debian's and Ubuntu's and Devuan's and Raspbian's copies of a package count once between
-- them. Ranking on `num_repos` instead measures how many releases a distribution supports,
-- which is a fact about the distribution and not about the software.
--
-- `first_seen` is 2018-03-01 for nearly all of these and that is a floor, not a fact: it is
-- when Repology began recording the column, and 340,350 projects share the timestamp.
--
-- The long tail behind the answer is enormous. Of the 1.47 million projects still packaged
-- somewhere, 1.31 million - 89% - are in exactly one family, and only 2,188 are in more than
-- thirty. Nearly all of the single-family ones come from PyPI, crates.io, RubyGems and the
-- other language indexes, which between them contribute hundreds of thousands of names no
-- operating system has ever packaged.
SELECT project,
       num_families AS families,
       num_repos AS repositories,
       num_repos_newest AS repositories_with_the_newest,
       first_seen,
       has_cves
FROM repology_projects
WHERE orphaned_at IS NULL
ORDER BY num_families DESC, project
LIMIT 1000;

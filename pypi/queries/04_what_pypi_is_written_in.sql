-- PyPI is not written in Python.
--
-- Or rather: it is mostly written in Python, and the rest of it is the reason Python is
-- usable for anything fast. Every numerical, cryptographic, image or database package on
-- PyPI is a thin Python surface over C, C++, Fortran, Cython or Rust, and the sdist carries
-- that source because the sdist is what gets compiled on install.
--
-- `pct_of_projects` is the share of projects that ship ANY line of each language, which is a
-- different and more interesting question than the share of lines: Fortran is a rounding
-- error by line count and sits under the packages that do the actual arithmetic.
SELECT language,
       formatReadableQuantity(sum(lines)) AS total_lines,
       uniqExact(name) AS projects,
       round(100 * projects / (SELECT count() FROM pypi_projects), 2) AS pct_of_projects
FROM pypi_files
WHERE skipped = '' AND language != '' AND lines > 0
GROUP BY language
ORDER BY sum(lines) DESC
LIMIT 1000;

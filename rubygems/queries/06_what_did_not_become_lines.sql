-- The filter, measured.
--
-- A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB.
-- Everything that fails is still in `rubygems_files` with a reason.
--
-- Gems are among the tidier packages in this collection - `gemspec` lists files explicitly,
-- so there is less accidental inclusion than in a PyPI sdist. What does appear is the
-- compiled output somebody shipped by mistake, vendored JavaScript for the asset pipeline,
-- and test fixtures.
SELECT if(skipped = '', 'read into rubygems_lines', skipped) AS outcome,
       formatReadableQuantity(count()) AS files,
       round(100 * count() / sum(count()) OVER (), 2) AS pct_of_files,
       formatReadableSize(sum(size)) AS bytes,
       round(100 * sum(size) / sum(sum(size)) OVER (), 2) AS pct_of_bytes,
       uniqExact(name) AS gems
FROM rubygems_files
GROUP BY skipped
ORDER BY sum(size) DESC;

-- The filter, measured.
--
-- Every corpus of source code is filtered and usually the filter is invisible. This one is
-- not: a file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB,
-- and everything that fails is still in `pypi_files` with a reason.
--
-- PyPI is the collection's best demonstration of why that matters. An sdist is whatever
-- `setup.py sdist` was told to include, and for a sizeable minority that means model weights,
-- reference corpora, bundled wheels, or a vendored copy of a C library - megabytes of
-- not-code sitting inside something called a source distribution. By file count the skipped
-- share is small; by bytes it is most of PyPI.
SELECT if(skipped = '', 'read into pypi_lines', skipped) AS outcome,
       formatReadableQuantity(count()) AS files,
       round(100 * count() / sum(count()) OVER (), 2) AS pct_of_files,
       formatReadableSize(sum(size)) AS bytes,
       round(100 * sum(size) / sum(sum(size)) OVER (), 2) AS pct_of_bytes,
       uniqExact(name) AS projects
FROM pypi_files
GROUP BY skipped
ORDER BY sum(size) DESC;

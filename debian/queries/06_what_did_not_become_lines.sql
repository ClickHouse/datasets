-- What is in Debian's source archive that this corpus does not contain, and why.
--
-- Debian is where the filter matters most. The largest source package in the archive is 3.3 GB
-- of TeX fonts; others are game assets, sample datasets, firmware blobs and pre-rendered
-- documentation. By file count the skipped share looks modest; by bytes it is most of the
-- archive, because a binary is large and a line of code is not.
--
-- Every file in every tarball has a row here, so this is the measurement rather than an
-- estimate of it.
SELECT
    if(skipped = '', 'read into lines', skipped) AS outcome,
    count() AS files,
    round(100 * count() / (SELECT count() FROM debian_files), 1) AS pct_of_files,
    formatReadableSize(sum(size)) AS bytes,
    round(100 * sum(size) / (SELECT sum(size) FROM debian_files), 1) AS pct_of_bytes
FROM debian_files
GROUP BY outcome
ORDER BY files DESC;

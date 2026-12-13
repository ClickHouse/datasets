-- Arch by size, and what a rolling release looks like from the inside.
--
-- `installed_size` against `compressed_size` gives the compression ratio per package, which
-- is rarely visible across a whole distribution at once. The outliers at the top are the
-- things that dominate a machine's disk: toolchains, language runtimes, texlive, the kernel
-- and its headers.
--
-- `build_date` is the other half. Arch has no release: every package carries the moment it
-- was last rebuilt, so the spread of these dates is a direct picture of how a rolling
-- distribution churns.
SELECT name,
       repo,
       version,
       formatReadableSize(installed_size) AS installed,
       formatReadableSize(compressed_size) AS download,
       round(installed_size / nullIf(compressed_size, 0), 1) AS compression,
       toDate(build_date) AS built,
       length(depends) AS deps
FROM arch_packages
ORDER BY installed_size DESC
LIMIT 1000;

-- The Linux kernel in every stable release. Its source package changed name four times -
-- kernel-source-2.0.x, kernel-source-2.4.x, linux-2.6, then linux - so each release's row is the
-- biggest kernel source package it shipped, by lines.
SELECT
    release,
    any(release_date) AS released,
    argMax(package, lines) AS kernel_package,
    argMax(version, lines) AS kernel_version,
    max(lines) AS kernel_lines,
    max(files) AS kernel_files,
    bar(max(lines), 0, 40000000, 40) AS size
FROM debian_release_packages
WHERE match(package, '^(kernel-source(-[0-9.]+)?|linux-2\\.6|linux)$')
GROUP BY release
ORDER BY released

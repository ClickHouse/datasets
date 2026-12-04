-- How .debs were compressed, release by release. The share of packages whose data.tar is gzip,
-- bzip2, xz or zstd - and the 0.939000 packages of 1996, which predate the ar format altogether.
SELECT
    release,
    any(release_date) AS released,
    count() AS packages,
    round(avg(has(deb_members, '0.939000')) * 100, 1) AS old_format_pct,
    round(avg(has(deb_members, 'data.tar.gz')) * 100, 1) AS gzip_pct,
    round(avg(has(deb_members, 'data.tar.bz2')) * 100, 1) AS bzip2_pct,
    round(avg(has(deb_members, 'data.tar.xz')) * 100, 1) AS xz_pct,
    round(avg(has(deb_members, 'data.tar.zst')) * 100, 1) AS zstd_pct,
    round(avg(has(deb_members, 'data.tar')) * 100, 1) AS uncompressed_pct
FROM debian_binary_release_packages
WHERE entries > 0
GROUP BY release
ORDER BY released

-- How Debian packaged its source, release by release. Format 1.0 is a tarball and one
-- .diff.gz; 3.0 (quilt), from squeeze, keeps upstream pristine and Debian's changes as a series
-- of patches in debian/patches; 3.0 (native) is software written for Debian. Until potato the
-- .dsc did not say, and before hamm most packages had no .dsc at all: `unstated_pct`.
SELECT
    release,
    any(release_date) AS released,
    count() AS source_packages,
    round(avg(format = '') * 100, 1) AS unstated_pct,
    round(avg(format = '1.0') * 100, 1) AS format_1_0_pct,
    round(avg(format = '3.0 (quilt)') * 100, 1) AS quilt_pct,
    round(avg(format = '3.0 (native)') * 100, 1) AS native_pct,
    round(avg(format NOT IN ('', '1.0', '3.0 (quilt)', '3.0 (native)')) * 100, 2) AS other_pct
FROM debian_release_packages
GROUP BY release
ORDER BY released

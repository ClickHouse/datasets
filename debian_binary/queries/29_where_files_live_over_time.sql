-- Where files live, release by release. The share of installed files under each top-level
-- directory. The filesystem layout moved twice - libraries into multiarch directories
-- (/usr/lib/x86_64-linux-gnu, from wheezy) and /bin, /sbin and /lib under /usr (bookworm).
SELECT
    release,
    any(p.release_date) AS released,
    count() AS files,
    round(avg(startsWith(path, '/usr/share/')) * 100, 1) AS usr_share_pct,
    round(avg(startsWith(path, '/usr/lib/')) * 100, 1) AS usr_lib_pct,
    round(avg(match(path, '^/usr/lib/[a-z0-9_]+-linux-gnu/')) * 100, 1) AS multiarch_pct,
    round(avg(match(path, '^/(bin|sbin|lib|lib64)/')) * 100, 2) AS root_bin_lib_pct,
    round(avg(startsWith(path, '/usr/X11R6/')) * 100, 2) AS x11r6_pct,
    round(avg(startsWith(path, '/etc/')) * 100, 2) AS etc_pct,
    round(avg(startsWith(path, '/opt/') OR startsWith(path, '/usr/local/')) * 100, 3) AS opt_or_local_pct
FROM debian_binary_release_files AS f
INNER JOIN
(
    SELECT DISTINCT release, release_date FROM debian_binary_release_packages
) AS p USING (release)
WHERE member = 'data' AND type = 'file'
GROUP BY release
ORDER BY released

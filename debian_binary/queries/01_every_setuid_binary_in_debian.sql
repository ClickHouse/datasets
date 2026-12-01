-- Every file Debian installs with the setuid or setgid bit. These are the programs that run
-- with privileges their caller does not have, which makes this the attack surface of a default
-- installation, listed in one query.
--
-- `mode` is the permission bits as the .deb's tar records them: 2048 is 0o4000 (setuid) and
-- 1024 is 0o2000 (setgid). Some packages set the bit at install time from a postinst
-- (dpkg-statoverride) instead, and those are not here; grep `member = 'control'` for them.
SELECT
    package,
    path,
    printf('%o', mode) AS octal_mode,
    owner_name,
    group_name,
    size
FROM debian_binary_files
WHERE member = 'data' AND type = 'file' AND bitAnd(mode, 3072) != 0
ORDER BY package, path;

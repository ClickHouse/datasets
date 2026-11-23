-- What the recipes actually contain.
--
-- An ebuild is bash with a fixed set of hook functions: `src_prepare` patches, `src_configure`
-- configures, `src_compile` builds, `src_install` installs into a staging root, `pkg_postinst`
-- runs on the user's machine afterwards. An ebuild that defines none of them is one where the
-- eclass did everything, which is the goal.
--
-- `|| die` is the other half of the idiom. Bash does not stop on error, so every command in an
-- ebuild that matters is followed by `|| die`, and the frequency of it is a fair measure of
-- how defensively this corpus is written compared with ordinary shell scripts.
--
-- This reads lines, so a phase named inside a comment counts the same as one defined. The
-- anchors are tight enough that it is close: a phase definition is at column zero by
-- convention and the regexes require it.
SELECT construct,
       count() AS occurrences,
       uniqExact(path) AS ebuilds,
       round(100 * ebuilds / (SELECT count() FROM gentoo_ebuilds), 1) AS pct_of_ebuilds
FROM
(
    SELECT l.path,
           multiIf(match(l.line, '^(src_prepare|src_unpack)\\(\\)'),     'src_prepare / src_unpack',
                   match(l.line, '^src_configure\\(\\)'),                'src_configure',
                   match(l.line, '^src_compile\\(\\)'),                  'src_compile',
                   match(l.line, '^src_install\\(\\)'),                  'src_install',
                   match(l.line, '^src_test\\(\\)'),                     'src_test',
                   match(l.line, '^pkg_(postinst|preinst|postrm|setup)\\(\\)'), 'pkg_* (runs on the user machine)',
                   match(l.line, '\\|\\|\\s*die'),                       '|| die',
                   match(l.line, '^\\s*eapply\\b'),                      'eapply (a patch was needed)',
                   match(l.line, '^\\s*ewarn\\b|^\\s*elog\\b'),          'ewarn / elog (a message to the user)',
                   match(l.line, '\\buse_enable\\b|\\buse_with\\b'),     'use_enable / use_with',
                   '') AS construct
    FROM gentoo_lines AS l
    WHERE endsWith(l.path, '.ebuild')
)
WHERE construct != ''
GROUP BY construct
ORDER BY ebuilds DESC;

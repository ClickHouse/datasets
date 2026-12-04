-- The languages of Debian's source, release by release. Each column is a language's share of
-- all the lines of text in that release, by file extension; what the other columns do not
-- name - documentation, data, build files - is the rest.
SELECT
    release,
    any(r.release_date) AS released,
    sum(lines) AS total_lines,
    round(sumIf(lines, language = 'C') / sum(lines) * 100, 1) AS c_pct,
    round(sumIf(lines, language = 'C++') / sum(lines) * 100, 1) AS cpp_pct,
    round(sumIf(lines, language = 'Python') / sum(lines) * 100, 1) AS python_pct,
    round(sumIf(lines, language = 'Java') / sum(lines) * 100, 1) AS java_pct,
    round(sumIf(lines, language = 'JavaScript') / sum(lines) * 100, 1) AS js_pct,
    round(sumIf(lines, language = 'Perl') / sum(lines) * 100, 1) AS perl_pct,
    round(sumIf(lines, language = 'Rust') / sum(lines) * 100, 2) AS rust_pct,
    round(sumIf(lines, language = 'Go') / sum(lines) * 100, 2) AS go_pct
FROM debian_release_files AS f
INNER JOIN (SELECT DISTINCT release, release_date FROM debian_release_packages) AS r USING (release)
WHERE skipped = ''
GROUP BY release
ORDER BY released

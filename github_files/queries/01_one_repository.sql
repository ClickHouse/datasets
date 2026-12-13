-- The largest files of one repository archive. path starts with '/<owner>@<repository>.zip::', and path is the sort key, so a prefix is one range.
SELECT path, size, is_valid_utf8
FROM github_files
WHERE startsWith(path, '/0--------------------------------------@Trivia-Crack-DNS.zip::')
ORDER BY size DESC
LIMIT 1000;

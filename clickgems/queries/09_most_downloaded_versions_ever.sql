-- The most downloaded gem versions of all time by RubyGems.org's own counter, with their release dates, from the weekly database dump.
SELECT r.name AS gem, v.number AS version, v.platform, toDate(v.created_at) AS released, d.count AS downloads
FROM clickgems_gem_downloads AS d
INNER JOIN clickgems_versions AS v ON v.id = d.version_id
INNER JOIN clickgems_rubygems AS r ON r.id = d.rubygem_id
WHERE d.version_id != 0
ORDER BY downloads DESC
LIMIT 1000;

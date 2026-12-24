-- The most upvoted reports.
SELECT upvotes, bounty, program, title, weakness, url
FROM hackerone_reports
ORDER BY upvotes DESC, id
LIMIT 1000;

-- Linus Torvalds on Usenet before Linux. The archive here runs out at the end of 1991 and does
-- not reach the announcement in comp.os.minix of 25 August; what it does hold is the months
-- before it, asking about gcc on minix-386 and offering a port of bash.
SELECT date, newsgroup, `from`, subject
FROM usenet_articles
WHERE positionCaseInsensitive(`from`, 'torvalds') > 0
   OR positionCaseInsensitive(body, 'linux') > 0
ORDER BY date
LIMIT 1000;

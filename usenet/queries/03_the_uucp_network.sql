-- The pre-internet network, reconstructed from the Path: header.
--
-- A bang path is the list of machines a message was relayed through, right to left:
-- `utzoo!utgpu!rutgers!ames!ncar!...` means it reached utzoo from utgpu, which got it from
-- rutgers, and so on. These are the busiest relay hosts of the late 1980s - the backbone.
SELECT hop,
       count() AS articles_relayed
FROM usenet_articles
ARRAY JOIN splitByChar('!', route) AS hop
WHERE route != '' AND hop != '' AND date > '1979-01-01'
GROUP BY hop
ORDER BY articles_relayed DESC
LIMIT 1000;

-- Users with the most answers.
SELECT any(OwnerUserId) AS UserId, OwnerDisplayName, count() AS c
FROM stackoverflow_posts WHERE OwnerDisplayName != '' AND PostTypeId = 'Answer' AND OwnerUserId != 0
GROUP BY OwnerDisplayName ORDER BY c DESC LIMIT 1000;

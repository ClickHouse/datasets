-- Most controversial posts: many upvotes and many downvotes that cancel out.
SELECT Id, Title, UpVotes, DownVotes, abs(UpVotes - DownVotes) AS controversial_ratio
FROM stackoverflow_posts
INNER JOIN
(
    SELECT PostId, countIf(VoteTypeId = 2) AS UpVotes, countIf(VoteTypeId = 3) AS DownVotes
    FROM stackoverflow_votes GROUP BY PostId HAVING UpVotes > 10 AND DownVotes > 10
) AS votes ON stackoverflow_posts.Id = votes.PostId
WHERE Title != ''
ORDER BY controversial_ratio ASC LIMIT 1000;

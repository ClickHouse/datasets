-- Likes and dislikes of ClickHouse videos (fast: uploader is the first key column).
SELECT title, like_count, dislike_count, view_count FROM youtube WHERE uploader = 'ClickHouse' ORDER BY dislike_count DESC LIMIT 1000;

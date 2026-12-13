-- ClickHouse related posts with the most views.
SELECT Id, Title, ViewCount, AnswerCount FROM stackoverflow_posts WHERE Title ILIKE '%ClickHouse%' ORDER BY ViewCount DESC LIMIT 1000;

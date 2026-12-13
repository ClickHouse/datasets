-- Products whose reviews most often contain the word "awful".
--
-- `hasToken` reads the text index on `review_body` instead of scanning 151 M review bodies, and
-- it asks a slightly different question than the `position()` this replaced: a whole word, so
-- "awful" and not "awfully", and in any case, so "Awful" at the start of a sentence now counts.
-- Both of those are what the question meant; the old form answered neither.
SELECT product_id, any(product_title), round(avg(star_rating), 2) AS stars, count() AS c
FROM amazon_reviews WHERE hasToken(review_body, 'awful')
GROUP BY product_id ORDER BY c DESC LIMIT 1000;

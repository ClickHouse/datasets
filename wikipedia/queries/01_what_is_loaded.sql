-- Every Wikipedia, by size, and how much of it is not articles.
--
-- `not_articles` is the reason this dataset uses the pages-meta-current dump rather than the
-- pages-articles one everybody loads. Articles are a little over half the pages; the rest is
-- talk, templates, categories, user pages and the project namespace where the rules live.
SELECT wiki,
       any(lang) AS lang,
       any(dump_date) AS dump,
       count() AS pages,
       countIf(namespace = 0) AS articles,
       round(countIf(namespace != 0) / count(), 3) AS not_articles,
       countIf(redirect != '') AS redirects,
       formatReadableSize(sum(text_bytes)) AS source
FROM wikipedia
GROUP BY wiki
ORDER BY pages DESC
LIMIT 40;

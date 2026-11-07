-- Which newspapers have been digitised most heavily.
--
-- A title with tens of thousands of pages is a daily that ran for decades and whose runs
-- survived; a title with a few hundred is a weekly that folded, or one where only a few
-- reels could be found. `lccn` resolves at https://www.loc.gov/item/<lccn>/ if you want to
-- know which paper it is.
SELECT lccn,
       count() AS pages,
       min(date) AS first_issue,
       max(date) AS last_issue,
       uniqExact(date) AS issues,
       round(avg(length(text))) AS mean_characters_a_page
FROM chronicling_america_pages
GROUP BY lccn
ORDER BY pages DESC
LIMIT 20;

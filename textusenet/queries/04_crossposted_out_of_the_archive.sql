-- The groups people crossposted INTO that this archive does not contain.
--
-- alt.*, comp.*, news.* and uk.* were never uploaded, so no article was loaded from them - but
-- their names appear all over the `newsgroups` arrays, because the hierarchies that WERE
-- uploaded crossposted into them constantly. This is the shadow of the missing half of Usenet,
-- visible only as the destinations its neighbours were writing to.
--
-- It is not a sample of those groups. It is the subset of them that this spool's hierarchies
-- happened to talk to.
SELECT splitByChar('.', g)[1] AS missing_hierarchy,
       count() AS crossposts,
       uniqExact(g) AS groups_named
FROM textusenet_articles
ARRAY JOIN newsgroups AS g
WHERE splitByChar('.', g)[1] IN ('alt', 'comp', 'news', 'uk', 'humanities', 'gnu')
GROUP BY missing_hierarchy
ORDER BY crossposts DESC;

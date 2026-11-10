-- What a wiki is made of, with the namespaces under their local names.
--
-- The numbers are the same on every Wikipedia and the names are not, so the join is what
-- makes this readable: namespace 14 is `Category` in English, `Categoria` in Corsican,
-- `Kategorie` in German.
--
-- Change the wiki to any of the 364. Namespace 828 is Lua - the modules that templates call.
SELECT p.namespace AS ns,
       any(n.name) AS called,
       count() AS pages,
       formatReadableSize(sum(p.text_bytes)) AS source,
       round(avg(p.text_bytes)) AS mean_bytes
FROM wikipedia AS p
LEFT JOIN wikipedia_namespaces AS n ON n.wiki = p.wiki AND n.namespace = p.namespace
WHERE p.wiki = 'cowiki'
GROUP BY ns
ORDER BY pages DESC;

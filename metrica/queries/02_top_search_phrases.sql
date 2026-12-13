-- Most popular search phrases that brought users to the sites.
SELECT SearchPhrase, count() AS c FROM metrica_hits WHERE SearchPhrase != '' GROUP BY SearchPhrase ORDER BY c DESC LIMIT 1000;

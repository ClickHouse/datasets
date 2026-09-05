-- Today's top 20 websites.
SELECT rank, domain FROM tranco WHERE date = (SELECT max(date) FROM tranco) AND rank > 0 ORDER BY rank LIMIT 20;

-- Today's top 20 domains.
SELECT rank, domain FROM cisco_umbrella WHERE date = (SELECT max(date) FROM cisco_umbrella) AND rank > 0 ORDER BY rank LIMIT 20;

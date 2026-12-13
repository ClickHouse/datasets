-- Most common site generators (WordPress, Wix, ...) from the <meta name="generator"> tag.
SELECT extract(generator, '^[^ 0-9]+') AS generator_family, count() AS sites FROM minicrawl WHERE date = (SELECT max(date) FROM minicrawl) AND generator != '' GROUP BY generator_family ORDER BY sites DESC LIMIT 1000;

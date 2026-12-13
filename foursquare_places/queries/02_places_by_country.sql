-- Places per country.
SELECT country, count() AS places FROM foursquare_places GROUP BY country ORDER BY places DESC LIMIT 1000;

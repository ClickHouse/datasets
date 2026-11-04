-- Species recorded within 5 km of a point (Kew Gardens, London).
SELECT species, class, count() AS records FROM gbif_occurrences WHERE greatCircleDistance(lon, lat, -0.2955, 51.4787) < 5000 AND species != '' GROUP BY species, class ORDER BY records DESC LIMIT 1000;

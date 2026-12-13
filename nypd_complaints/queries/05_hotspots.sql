-- Geographic hotspots: the 200 m x 200 m grid cells with the most complaints (geohash precision 7).
SELECT geohashEncode(Longitude, Latitude, 7) AS cell, count() AS complaints, any(borough) AS borough, topK(3)(offense_description) AS top_offenses
FROM nypd_complaints WHERE Latitude != 0 GROUP BY cell ORDER BY complaints DESC LIMIT 1000;

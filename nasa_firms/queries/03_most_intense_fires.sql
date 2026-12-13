-- The most intense detections (fire radiative power) of the last year.
SELECT timestamp, country, lat, lon, frp, brightness, confidence FROM firms WHERE acq_date >= today() - 365 AND confidence = 'h' ORDER BY frp DESC LIMIT 1000;

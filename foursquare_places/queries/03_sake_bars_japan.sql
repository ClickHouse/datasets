-- Sake bars in Japan.
SELECT name, locality, latitude, longitude FROM foursquare_places WHERE country = 'JP' AND has(fsq_category_labels, 'Dining and Drinking > Bar > Sake Bar') LIMIT 1000;

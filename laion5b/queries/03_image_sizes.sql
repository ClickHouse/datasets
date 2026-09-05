-- Distribution of original image sizes.
SELECT quantiles(0.1, 0.5, 0.9, 0.99)(original_width) AS width, quantiles(0.1, 0.5, 0.9, 0.99)(original_height) AS height FROM laion_5b_100m;

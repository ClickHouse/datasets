-- The directory by nation: how many postcodes, how many still in use, how many unlocated.
SELECT country_code,
       count() AS postcodes,
       countIf(terminated IS NULL) AS still_in_use,
       countIf(latitude IS NULL) AS no_grid_reference,
       uniqExactIf(local_authority_code, local_authority_code != '') AS local_authorities,
       min(introduced) AS earliest
FROM uk_postcodes
GROUP BY country_code
ORDER BY postcodes DESC;

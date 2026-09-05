-- Total confirmed cases recorded in the dataset (all locations, including sub-national duplicates).
SELECT formatReadableQuantity(sum(new_confirmed)) FROM covid19;

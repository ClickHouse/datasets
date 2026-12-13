-- The dishes that appear on the most menus.
SELECT name, menus_appeared, times_appeared, first_appeared, last_appeared
FROM menus_dish
ORDER BY menus_appeared DESC
LIMIT 1000;

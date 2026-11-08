# New York Public Library menus — historical restaurant menus, dish by dish, with prices

Historical menus of hotels, restaurants and cafés collected by the New York Public Library,
with dishes and their prices: 1.3 million menu items from about 17 thousand menus, mostly
from the 1850s to the 2010s. The data comes from a library archive, so it is incomplete and
not ideal for statistics, but it is delicious.

- Source: https://www.nypl.org/research/support/whats-on-the-menu (public domain)
- Raw dump mirrored at `raw/menus/` in the bucket.
- Updates: none (static; NYPL publishes new dumps occasionally, re-run `populate` with `MENUS_DUMP=<file>`).

## Tables

| Table | Rows | Description |
|---|---|---|
| `menus_menu` | 17 k | Menus: restaurant, date, venue, currency, ... |
| `menus_menu_page` | 66 k | Pages of the menus (every page belongs to a menu) |
| `menus_dish` | 423 k | Dishes with aggregate statistics |
| `menus_menu_item` | 1.3 M | Menu items: a dish with a price on a menu page |
| `menus_menu_item_denorm` | 1.3 M | All of the above joined into one flat table |

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic SETTINGS disk = 'datasets';
```

or a single table with `./attach.sh table menus menus_menu_item_denorm`.

## Example queries

See [`queries/`](queries/). Start with the average price of dishes by decade
([01](queries/01_average_prices_by_decade.sql)) or of caviar ([04](queries/04_caviar.sql)).

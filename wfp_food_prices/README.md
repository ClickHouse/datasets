# wfp_food_prices — what food costs in the markets the World Food Programme watches

4.7 million monthly prices of food and other basics from about 5,000 markets in 99 countries,
1990 to last month: maize in Malawi, bread in Kabul, millet in Niger, rice in Myanmar, plus
fuel, soap and daily wages. Collected by the World Food Programme where it works, which is mostly
where food security is at stake.

- Source: [WFP food prices on the Humanitarian Data Exchange](https://data.humdata.org/dataset/global-wfp-food-prices)
- License: [CC BY 3.0 IGO](https://creativecommons.org/licenses/by/3.0/igo/legalcode),
  attribute to the World Food Programme; the text ships as [`LICENSE-wfp.txt`](LICENSE-wfp.txt)
- Updates: daily check; WFP regenerates the files about weekly

## Tables

| Table | Rows | Description |
|---|---|---|
| `wfp_food_prices` | 4,705,412 | one per market, commodity, unit, price type, currency and month |
| `wfp_food_prices_markets` | 11,570 | every market WFP has registered, with coordinates |
| `wfp_food_prices_commodities` | 1,218 | commodity ids, names and categories |
| `wfp_food_prices_currencies` | 128 | currency codes and names |
| `wfp_food_prices_files` | 40 per build | which HDX files each build read, with row counts |

## Reading a price

A row is the price of one commodity in one unit (`KG`, `L`, `50 KG`, `Day` for a wage), of one
type (`Retail`, `Wholesale`, `Producer`, `Farm Gate`), in one market, for one month. `date` is
always the 15th: it names the month, not a day. `price` is in the local `currency`; `usd_price`
is the same price at WFP's exchange rate for that month.

**`price_flag` matters.** `actual` is a price collected in that market. `aggregate` is WFP's own
average over several markets — filed under a market such as `National Average`, a region, or a
city like Kabul. A third of the rows since 2020 are aggregates; averaging them together with the
markets they summarise counts those markets twice.

```sql
SELECT toMonth(date) AS month, round(avg(price), 1) AS mwk_per_kg
FROM datasets.wfp_food_prices
WHERE country_iso3 = 'MWI' AND commodity = 'Maize' AND price_type = 'Retail'
  AND price_flag = 'actual' AND toYear(date) = 2024
GROUP BY month ORDER BY month
```

Seasonality is the first thing the data shows. In Malawi, the median maize price in December is
**1.32×** its yearly average and in May **0.74×** — the price runs up as the last harvest's stock
runs out ([queries/04](queries/04_the_hungry_season.sql)).

## Coverage grew a lot

The early 1990s are a handful of series in two to ten countries. Coverage reached ~1,800 markets
in 2019 and roughly doubled in 2020, when WFP expanded remote monitoring; since then it has been
2,700–3,000 markets a year. A count of rows, markets or commodities across years is mostly a
count of how much WFP was watching ([queries/01](queries/01_what_is_loaded.sql)).

## Known problems in the source

- **Dollar prices are only as good as WFP's exchange rate.** In Yemen the rial prices are
  converted at about 238 to the dollar, the old official rate, while government-held markets
  trade at several times that, so Yemen's `usd_price` overstates the dollar cost several-fold.
  Comparisons within a country over time are safer in local currency.
- 2,455 rows have no `usd_price`.
- 41 markets have no coordinates; aggregates are entered as markets, so not every
  `market_id` is a place.

## How the load works

HDX holds one global CSV of prices per year plus the three lists. WFP regenerates them from its
database — recent years about weekly, old years every few weeks — so no year is final. The total
is 600 MB, so when any file's `last_modified` changes, that file is fetched and all four tables are
rebuilt from local copies and swapped in. A replace cannot double-count. The files are read by
position, with every header checked first, and the build refuses to swap unless every price
names a market and commodity in the lists and the source's key is unique.

# UK property prices — every residential sale in England and Wales since 1995

Every residential property transaction in England and Wales since 1995: price, date, postcode, address,
property type, new-build flag and tenure; about 29 million rows and growing monthly.

- Source: https://www.gov.uk/government/statistical-data-sets/price-paid-data-downloads (`pp-complete.csv`);
  field descriptions: https://www.gov.uk/guidance/about-the-price-paid-data
- Contains HM Land Registry data © Crown copyright and database right. Licensed under the Open Government Licence v3.0.
- Raw file mirrored at `raw/uk_price_paid/<year-month>/pp-complete.csv`
- Updates: weekly full rebuild (Land Registry publishes monthly and corrects history)

## Tables

| Table | Rows | Description |
|---|---|---|
| `uk_price_paid` | 29 M | One row per transaction, with a projection for (town, year) aggregates |

## Example queries

See [`queries/`](queries/).

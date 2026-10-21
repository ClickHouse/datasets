# epc — every Energy Performance Certificate in England and Wales, mapped

17,332,399 certificates across 344 local authorities, each with the grade the assessor gave,
the grade they thought the property could reach, and a point on the ground.

- Source: the [Source Cooperative mirror](https://source.coop/addresscloud/epc) of the
  [EPC register](https://epc.opendatacommunities.org/) for England and Wales
- License: Open Government Licence v3.0
- Updates: reload; the register itself is updated continuously but this extract is a snapshot

## Tables

| Table | Rows | Description |
|---|---|---|
| `epc` | 17,332,399 | one **certificate** — UPRN, authority, current and potential rating, position |

## One row is one certificate, not one building

A property is reassessed whenever it is sold again or improved, and each assessment lodges a
new certificate. **26% of UPRNs here carry more than one row**, and for more than half of those
the rating differs between rows.

## And there is no date, which is the thing to know before using it

The source register has a lodgement date and eighty-odd other columns. This extract has five,
and the date is not among them — so **the repeated rows cannot be ordered and "what is this
property's current rating" is not answerable from this table.** `queries/04` shows the scale of
it directly.

What the table *is* good for: counting certificates, comparing authorities, and mapping where
the grades fall. What it is not good for: the state of any individual building today. For that,
go to [the register](https://epc.opendatacommunities.org/) — it is free but behind a
click-through registration, which is why this dataset loads the mirror instead.

## Potential is a model, not a measurement

`potential_rating` is the grade the property would reach if the assessor's recommended work
were done. It assumes the work is done properly and that the building behaves the way the
Standard Assessment Procedure says it will. It is a decent proxy for how much work a building
needs and a poor one for how much work it will get.

The monitor asserts potential is never *worse* than current, which holds for all but a fraction
of a percent.

## A few certificates are graded `INVALID!`

79 of them, written literally that way in the source. They are kept as published rather than
blanked, because a value the register chose to emit is information about the register.

## Joining to the rest of the collection

The extract has no address and no postcode — just a UPRN and a coordinate — so joins are
geographic. `lat`/`lon` and the materialised `mercator_x`/`mercator_y` put it in the same frame
as [`uk_postcodes`](../uk_postcodes/), [`microsoft_buildings`](../microsoft_buildings/) and
[`overture`](../overture/). To compare efficiency with prices, aggregate
[`uk_price_paid`](../uk_price_paid/) to an authority and join on the name:

```sql
SELECT e.local_authority_name,
       round(100.0 * countIf(e.current_rating IN ('A','B','C')) / count(), 1) AS pct_c_or_better,
       any(p.price) AS mean_price
FROM datasets.epc AS e
INNER JOIN (SELECT town, round(avg(price)) AS price FROM datasets.uk_price_paid
            WHERE date >= '2020-01-01' GROUP BY town) AS p
        ON upper(p.town) = upper(e.local_authority_name)
GROUP BY e.local_authority_name
```

## Loading

```
epc/populate/run.sh      # about two minutes
```

344 GeoParquet files, one per authority, ~290 MB in total — small enough that the whole set
goes through one staging table and swaps in whole, so a partial load is never visible.

The geometry is read as **raw WKB and unpacked by byte offset**, because that does not depend
on how a given ClickHouse version renders GeoParquet. That is also the one thing here that
could be wrong without any row count noticing, so the loader refuses the swap if more than a
thousandth of the certificates fall outside England and Wales, and the monitor checks it again
afterwards.

## See also

- [`uk_postcodes`](../uk_postcodes/) — postcodes and the forty geographies they sit in
- [`uk_price_paid`](../uk_price_paid/) — what the houses sold for

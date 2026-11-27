# dvf — every property sale in France for the last five years

7.3 million property sales in 20.1 million rows: every sale, off-plan purchase, auction, exchange and
expropriation recorded by the French tax administration between July 2021 and June 2026, with the
price, address, cadastral parcel, what was sold (house, flat, outbuilding, commercial premises,
land) and a coordinate for each parcel.

- Source: [Demandes de valeurs foncières géolocalisées](https://www.data.gouv.fr/datasets/demandes-de-valeurs-foncieres-geolocalisees)
  (geo-dvf), Etalab's normalised and geocoded edition of the DGFiP's
  [DVF](https://www.data.gouv.fr/datasets/demandes-de-valeurs-foncieres) files; schema documented at
  [etalab/dvf](https://github.com/etalab/dvf)
- Direction générale des Finances publiques, under the
  [Licence Ouverte / Open Licence 2.0](https://www.etalab.gouv.fr/licence-ouverte-open-licence/),
  together with the DGFiP's
  [conditions générales d'utilisation](https://static.data.gouv.fr/resources/demandes-de-valeurs-foncieres/20201026-172435/conditions-generales-dutilisation-20201016.pdf)
- Raw files mirrored at `raw/dvf/<year-month>/full-<period>.csv.gz`
- Updates: checked every Monday; rebuilt when data.gouv.fr publishes a new release (April and October)

## Tables

| Table | Rows | Description |
|---|---|---|
| `dvf` | 20.1 M | one row per parcel and per building or flat of each sale, with geo-dvf's column names |
| `dvf_files` | 6 | the files of the release loaded, with the rows and sales counted in each |

## One row is not one sale

A sale (`id_mutation`) is split into a row per parcel and per building, flat or outbuilding on it,
and **`valeur_fonciere` is the price of the whole sale, repeated on every one of its rows**. The
median sale has 2 rows, one in a hundred has 14 or more, and one portfolio sale has 19,482. Summed
over rows, the 2022 market comes out at 13,013 billion euros; collapsed to sales it is 422 billion:

```sql
SELECT id_mutation, any(date_mutation) AS date, any(valeur_fonciere) AS price,
       sumIf(surface_reelle_bati, code_type_local = 2) AS flat_m2
FROM datasets.dvf
WHERE nature_mutation = 'Vente'
GROUP BY id_mutation
HAVING countIf(code_type_local = 2) = 1 AND countIf(code_type_local IN (1, 4)) = 0
```

That is a sale of exactly one flat (with or without a cellar or parking space), the safe base for
a price per square metre - see [`queries/02`](queries/02_price_per_square_metre_by_department.sql).

## Things to know before querying

- **Five years, not the whole history.** The law (article L112 A of the Livre des procédures
  fiscales) has the administration publish the sales of the last five years, and each release
  drops the oldest half-year. 2014-2020 were published once and are no longer on any official
  server. Because the DGFiP's terms treat the rows as personal data, this table mirrors the
  official window: each release replaces it, and sales that leave the source leave the table.
- **Not all of France.** Alsace-Moselle (departments 57, 67 and 68) and Mayotte keep their land
  registers under a different system and are absent: 97 departments.
- **Off-plan sales mostly describe no building**, because it does not exist yet: 263,106 of the
  381,453 VEFA sales list only land and lots. Count them by `nature_mutation`.
- **Gaps.** 185,287 rows have no price and 571,938 no coordinate. `id_mutation` is Etalab's
  numbering within a release, not a DGFiP identifier.
- **Reuse conditions.** The DGFiP's terms forbid any reuse that re-identifies the people involved
  and require that the rows not be indexed by search engines. Aggregate in what you publish.

## Example queries

See [`queries/`](queries/): why rows are not sales, the price of a flat per m² by department,
Paris by arrondissement since 2022, home sales by month through the rate shock, and where France
builds off-plan.

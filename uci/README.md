# uci — the UCI Machine Learning Repository: its catalogue and twenty classics

The datasets machine learning grew up on — Iris, Adult, Covertype, HIGGS, KDD Cup 1999, Mushroom,
Wine Quality and the rest — each as a table, faithful to the files their donors left, and beside
them the repository's catalogue of all 690 datasets it holds, with every variable they declare.

- Source: the [UCI Machine Learning Repository](https://archive.ics.uci.edu), University of California, Irvine
  (Kelly, Longjohn and Nottingham); KDD Cup 1999 from the Wayback Machine's copies of
  kdd.ics.uci.edu and scikit-learn's mirror, see below
- License: each dataset carries its own, stated on its page and recorded in `uci_datasets.licence`.
  Every dataset loaded as a table here is [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) —
  cite the donors; the catalogue's `citation`, `creators` and `intro_paper` columns say whom
- Size: 23.4 M rows across the twenty-one tables

## Tables

| Table | Rows | Description |
|---|---|---|
| `uci_datasets` | 690 | the repository's catalogue: one row per dataset, with its variables and licence |
| `uci_kddcup99` | 5,703,481 | KDD Cup 1999 network intrusions: full training set, the 10% set, the labelled test set |
| `uci_higgs` | 11,000,000 | simulated Higgs boson decays and background, 28 features |
| `uci_susy` | 5,000,000 | simulated supersymmetric particle production and background, 18 features |
| `uci_poker_hand` | 1,025,010 | five-card poker hands and what they are |
| `uci_covertype` | 581,012 | forest cover type of 30 m cells in Colorado, from cartography |
| `uci_adult` | 48,842 | 1994 US census records, income above or below $50,000 |
| `uci_bank_marketing` | 49,732 | a Portuguese bank's telephone campaigns, 2008–2010 |
| `uci_bank_marketing_additional` | 45,307 | the same campaigns, a later extract with economic indicators |
| `uci_letter_recognition` | 20,000 | 26 capital letters in twenty fonts, as sixteen statistics |
| `uci_pen_handwriting` | 10,992 | digits written on a tablet, eight pen positions each ("pendigits") |
| `uci_mushroom` | 8,124 | edible or poisonous, from 22 field-guide attributes |
| `uci_wine_quality` | 6,497 | Portuguese vinho verde, red and white, chemistry and tasters' grades |
| `uci_optical_handwriting` | 5,620 | handwritten digits as 8 × 8 grids ("optdigits", scikit-learn's `load_digits`) |
| `uci_spambase` | 4,601 | emails at Hewlett-Packard, spam or not |
| `uci_abalone` | 4,177 | abalone measurements and age in rings |
| `uci_car_evaluation` | 1,728 | every combination of six car attributes, rated by a decision model |
| `uci_heart_disease` | 920 | angiography patients at four clinics |
| `uci_auto_mpg` | 804 | fuel economy of 1970–1982 cars, both published versions |
| `uci_breast_cancer_wisconsin` | 569 | breast mass cell nuclei, malignant or benign (the diagnostic set) |
| `uci_iris` | 300 | Fisher's iris flowers — both versions the repository ships |
| `uci_wine` | 178 | chemistry of three Italian cultivars |

Every table keeps the source's own order in `row` (the line of the file, from 1), and a `file`
column wherever the dataset ships more than one file. That matters more than it looks: HIGGS,
SUSY and Covertype define their train and test splits by position, and Adult, Poker Hand and the
two handwriting sets by file.

```sql
-- The HIGGS test set, as every published result uses it: the last 500,000 rows of the file.
SELECT label, count() FROM datasets.uci_higgs WHERE row > 10500000 GROUP BY label
```

## Faithful, defects included

Missing values are `NULL` where the source writes `?`, and kept as written where it uses a value
instead (`unknown` in Bank Marketing, `0` for cholesterol in Heart Disease). Column names are the
documented ones in snake case; the column order is the file's, not the API's. Each table's
definition explains what is in it. The defects worth knowing before using any of this:

- **Iris comes in two versions.** `iris.data` is the file as distributed since 1988;
  `bezdekIris.data` restores two flowers (rows 35 and 38) to the values in Fisher's paper. Much of
  the literature used the first. `file` picks one.
- **Adult's test labels end in a full stop** (`>50K.`), the training labels do not, and its first
  line is junk (`|1x3 Cross validator`). `income` is normalised; `income_raw` is as written.
- **KDD Cup 1999 is 78% duplicates**, and two floods are 79% of it — see `queries/04`. Its test set
  has 17 attack types the training data does not, which have no `attack_category`.
- **KDD Cup 1999 is no longer in the repository.** Its zip holds symlinks to
  `../../../../../kdd0/databases/kddcup99/...` where the three data files were, and kdd.ics.uci.edu
  answers 403. The loader takes the files from the Wayback Machine's captures (and scikit-learn's
  figshare mirror for the two training files) and checks each against the SHA-1 the Wayback
  Machine recorded for the original in every capture since 2007 — they are the original files
  byte for byte. The loader also refuses to unpack any zip containing a symlink.
- **Heart Disease outside Cleveland is mostly missing**: `ca` is absent for 607 of 617 patients
  and `thal` for 484, and a missing cholesterol is written `0` for 172. Almost every paper uses
  Cleveland only.
- **HIGGS and SUSY are float32**, printed with eighteen digits. The loader stores Float32 and
  refuses any value that does not round-trip, so nothing is lost.
- **Bank Marketing's `duration` leaks the target**: it is the length of the call whose outcome is
  being predicted. The documentation says to drop it from realistic models.

## The catalogue

`uci_datasets` is the repository's API (`/api/dataset?id=<id>`) for every dataset it lists, one
row each, with the document itself in `api_json` and the `variables` as an array of tuples —
CATALOGUE_VARIABLES of them across the repository. The licence is not in the API; it is read from
each dataset's page, from the section headed License (a donor's own description can disagree:
dataset 250's says CC BY-SA, its licence section says CC BY 4.0, and the table records the
latter).

The API is not always right about the files, and the tables here measured where:

- `num_instances` is 4,000,000 for KDD Cup 1999, whose full file has 4,898,431 rows;
- `variables` is in the wrong order for Covertype (the target sits between two wilderness
  columns) and Auto MPG, and has blank names for HIGGS, SUSY and KDD Cup 1999;
- `missing_values_symbol` says NaN for Adult, Mushroom and Heart Disease, which use `?`;
- Heart Disease's `oldpeak` is typed Integer and is a decimal.

```sql
-- The biggest datasets in the repository, by rows and by declared variables.
SELECT id, name, area, num_instances, length(variables) AS variables, licence
FROM datasets.uci_datasets ORDER BY num_instances DESC LIMIT 10
```

## Drawing the digits

`queries/06` renders 256 of the optical handwriting digits with `FORMAT PNG` — each is an 8 × 8
grid of ink counts, 0 to 16, and the query enlarges them onto a 16 × 16 contact sheet:

```bash
clickhouse client --database datasets --queries-file uci/queries/06_render_the_handwriting.sql --format PNG > digits.png
```

![256 handwritten digits, rendered by ClickHouse](images/handwriting.png)

## Example queries

- `01_what_is_loaded.sql` — the tables, their rows and sizes
- `02_the_repository_by_decade.sql` — the catalogue by decade and subject
- `03_iris_nearest_neighbours.sql` — k-nearest-neighbour classification of the iris flowers, leave-one-out, in SQL
- `04_kddcup99_is_mostly_duplicates.sql` — how much of KDD Cup 1999 is repetition
- `05_higgs_which_features_separate.sql` — each HIGGS feature's effect size between signal and background
- `06_render_the_handwriting.sql` — a contact sheet of handwritten digits, as a PNG
- `07_poker_hands_against_probability.sql` — the million test hands against the combinatorics
- `08_adult_the_full_stop.sql` — Adult's mismatched labels

## Loading

`populate/run.sh` loads every table, each replaced whole through a staging table, and refuses to
swap one whose staged count differs from what the dataset documents. Everything is static, so
there is no update; `UCI_TABLES='iris adult'` reloads only those. The catalogue fetch is about
1,400 requests, made one at a time and cached in the work directory; `UCI_CATALOG_REFRESH=1`
fetches it afresh.

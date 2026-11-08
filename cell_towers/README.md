# Cell towers — 43 million of them worldwide, from OpenCelliD

Locations and metadata of about 43 million cell towers (GSM, UMTS, LTE, CDMA, 5G NR) worldwide
from [OpenCelliD](https://www.opencellid.org/), the largest open database of cell towers.
This is the 2021 snapshot redistributed by ClickHouse; the up-to-date database requires an
OpenCelliD account.

- License: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)
- Column documentation: https://community.opencellid.org/t/documenting-the-columns-in-the-downloadable-cells-database-csv/186
- Updates: none (static snapshot)

## Tables

| Table | Rows | Description |
|---|---|---|
| `cell_towers` | 43 M | One row per cell: radio type, MCC/MNC, LAC/CID, position, range, samples, timestamps |

## Example queries

See [`queries/`](queries/): towers by radio type, by country, around a point, and the densest places on Earth.

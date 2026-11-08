# Taiwan historical weather — 132 million hourly and daily observations

132 million hourly and daily meteorological observations from Taiwan's Central Weather Administration
and agricultural stations, 1896-2023: pressure, temperature, dew point, humidity, wind, precipitation,
sunshine, soil temperatures, and more. Pre-processed into one row per station and observation time.

- Source: https://github.com/Raingel/historical_weather (preprocessed archive on Google Cloud Storage);
  station list: https://github.com/Raingel/weather_station_list
- Raw archive mirrored at `raw/tw_weather/`
- Updates: none (covers through 2023)
- Citation: Ou, J.-H. et al., 2023. Application-oriented deep learning model for early warning of rice blast in Taiwan. Ecological Informatics 73, 101950.

## Tables

| Table | Rows | Description |
|---|---|---|
| `tw_weather` | 132 M | One row per station and time; missing measurements are NULL (`Cloud Amount` is `CloudAmount`) |

## Example queries

See [`queries/`](queries/).

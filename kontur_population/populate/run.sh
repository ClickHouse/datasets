#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Downloads the GeoPackage release (KONTUR_VERSION, default 20231101), mirrors it and loads the hexagon centroids.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws curl python3
create_tables
V="${KONTUR_VERSION:-20231101}"
cd "$WORK_DIR"
fetch "https://geodata-eu-central-1-kontur-public.s3.eu-central-1.amazonaws.com/kontur_datasets/kontur_population_$V.gpkg.gz" "kontur_population_$V.gpkg.gz"
r2_upload "kontur_population_$V.gpkg.gz" "$(r2_raw_prefix "kontur_population_$V.gpkg.gz")"
gunzip -kf "kontur_population_$V.gpkg.gz"
s="$(create_staging kontur_population)"
python3 "$DATASET_DIR/populate/convert.py" "kontur_population_$V.gpkg" | ch --query "INSERT INTO \`$DB\`.\`$s\` (lat, lon, population, h3) FORMAT TSV"
replace_from_staging kontur_population "$s"
rm -f "kontur_population_$V.gpkg"
log "done: $(table_rows kontur_population) hexagons"

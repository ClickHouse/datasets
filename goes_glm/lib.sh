GLM_SAT="${GLM_SAT:-noaa-goes19}"   # GOES-East: noaa-goes16 before 2025-04-07, noaa-goes19 after
glm_sat_for() { [ "$1" \< "2025-04-07" ] && echo noaa-goes16 || echo "$GLM_SAT"; }
# glm_load_hour <YYYY-MM-DD> <HH>: fetches the ~180 granules of the hour, decodes them and inserts the flashes.
glm_load_hour() {
    local d="$1" hh="$2" sat y doy prefix keys
    sat="$(glm_sat_for "$d")"; y="$(date -u -d "$d" +%Y)"; doy="$(date -u -d "$d" +%j)"
    prefix="GLM-L2-LCFA/$y/$doy/$hh/"
    keys="$(curl -sS "https://$sat.s3.amazonaws.com/?list-type=2&prefix=$prefix&max-keys=1000" | grep -oE '<Key>[^<]*</Key>' | sed -E 's/<\/?Key>//g')"
    [ -n "$keys" ] || return 2
    rm -rf gl && mkdir gl
    # DOUBLE QUOTES AROUND $(basename {}), NOT SINGLE. In single quotes the substitution never
    # runs, so curl was handed a literal path - gl/$(basename GLM-L2-LCFA/2025/179/04/OR_...nc) -
    # whose embedded slashes name directories that do not exist, and every granule failed with
    #     curl: (23) client returned ERROR on write of 16384 bytes
    # one line per granule, 2.29 million of them in a single run, ending in "No data to insert"
    # because nothing ever reached the pipe. This loader had never fetched a file.
    printf '%s\n' "$keys" | xargs -P 24 -I{} sh -c "curl -sfS 'https://$sat.s3.amazonaws.com/{}' -o \"gl/\$(basename {})\" && python3 '$DATASET_DIR/convert.py' \"gl/\$(basename {})\"; rm -f \"gl/\$(basename {})\"" \
        | ch --query "INSERT INTO \`$DB\`.glm_lightning (timestamp, lat, lon, energy, area) FORMAT TSV"
    rm -rf gl
}

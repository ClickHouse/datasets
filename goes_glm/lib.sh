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
    # Double quotes around $(basename {}), NOT SINGLE. In single quotes the substitution never
    # runs, so curl was handed a literal path - gl/$(basename GLM-L2-LCFA/2025/179/04/OR_...nc) -
    # whose embedded slashes name directories that do not exist, and every granule failed with
    #     curl: (23) client returned ERROR on write of 16384 bytes
    # one line per granule, 2.29 million of them in a single run, ending in "No data to insert"
    # because nothing ever reached the pipe. This loader had never fetched a file.
    # Each converter writes its own file; the insert reads them afterwards. They used to share one
    # stdout piped straight into the insert, and a pipe only guarantees atomic writes up to
    # PIPE_BUF (4 KiB on Linux) while Python flushes in 8 KiB blocks - so with -P 24 the blocks
    # interleaved and spliced one granule's half-written row into another's:
    #     Column 3, name: energy, type: Float32, parsed text: "2.028507e-12026"
    #     ERROR: garbage after Float32: "-11-04 06:"
    # that being a row's last field with the next row's "2026-11-04 06:..." run onto it. Every
    # hourly run died on it, so the table had not advanced in 78 days.
    printf '%s\n' "$keys" | xargs -P 24 -I{} sh -c "curl -sfS 'https://$sat.s3.amazonaws.com/{}' -o \"gl/\$(basename {})\" && python3 '$DATASET_DIR/convert.py' \"gl/\$(basename {})\" > \"gl/\$(basename {}).tsv\"; rm -f \"gl/\$(basename {})\""
    # `cat` over the glob rather than a second xargs: an hour is ~180 granules, well inside the
    # argument limit, and one insert keeps it to one part.
    if ls gl/*.tsv >/dev/null 2>&1; then
        cat gl/*.tsv | ch --query "INSERT INTO \`$DB\`.glm_lightning (timestamp, lat, lon, energy, area) FORMAT TSV"
    else
        rm -rf gl
        return 2
    fi
    rm -rf gl
}

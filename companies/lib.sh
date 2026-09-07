# The BigPicture free company dataset, 2023 Q4: one gzipped CSV of 17 M companies.
#
# BigPicture's own download needs an account, but BigPicture also published the same file on Hugging
# Face, ungated and tagged odc-by, which is what this loader uses. The company was acquired in 2025 and
# the dataset stopped at 2023 Q4, so this is a snapshot and there is nothing to update.
COMPANIES_URL="https://huggingface.co/datasets/bigpictureio/companies-2023-q4-sm/resolve/main/companies-2023-q4-sm.csv.gz"

# companies_load <staging table>
companies_load() {
    local t="$1" d; d="$(today_utc)"
    cd "$WORK_DIR"
    fetch_raw "$COMPANIES_URL" companies.csv.gz "$(r2_raw_prefix "$d/companies-2023-q4-sm.csv.gz")"
    ch_insert_local "$t" "
        SELECT
            handle, name, website, industry, size, type,
            -- Founding years run from the plausible (1288, a Swedish mine) to the impossible; the
            -- range keeps the column meaningful without deciding which side of 1500 is real.
            multiIf(f BETWEEN 1000 AND toYear(today()), f, 0) AS founded,
            city, state, country_code
        FROM (
            SELECT *, toUInt16OrZero(founded) AS f
            FROM file('companies.csv.gz', CSVWithNames,
                'handle String, name String, website String, industry String, size String,
                 type String, founded String, city String, state String, country_code String')
        )
        WHERE notEmpty(handle)" --input_format_csv_empty_as_default 1
    rm -f companies.csv.gz
}

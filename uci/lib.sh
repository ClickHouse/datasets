# The UCI Machine Learning Repository: its catalogue, and the classic datasets in it.
#
# https://archive.ics.uci.edu  -  each dataset page states its own licence; every one loaded as a
# table here says CC BY 4.0, and uci_datasets.licence records it for all of them.
#
# Two kinds of work. The catalogue is one API document and one web page per dataset - the API has
# everything except the licence, which only the page states. The classic datasets are each a zip
# of the files as their donors left them: no header, comma or whitespace separated, '?' for a
# missing value. Each is read positionally into a declared structure by clickhouse-local, so a
# column the file does not have is an error rather than a silently empty column.
#
# A table is the unit, and it is replaced whole through a staging table: every source is static,
# small enough to reload in minutes, and a staged count that differs from the count the dataset
# documents stops the swap.
UCI_BASE="${UCI_BASE:-https://archive.ics.uci.edu}"
UCI_SRC="$WORK_DIR/src"

# uci_zip <id> <slug> -> extracts https://archive.ics.uci.edu/static/public/<id>/<slug>.zip into
# $UCI_SRC/<id>/ and prints the directory.
#
# The archives are untrusted, and one of them proves the point: KDD Cup 1999's zip holds its
# three data files as symlinks to ../../../../../kdd0/databases/... - placeholders for files the
# server never packed. unzip recreates them faithfully. So a zip with any symlink member is
# refused, and that dataset is fetched from elsewhere (uci_kdd_fetch).
uci_zip() {
    local id="$1" slug="$2" z="$WORK_DIR/zips/$1.zip" d="$UCI_SRC/$1"
    mkdir -p "$WORK_DIR/zips"
    if [ ! -s "$z" ]; then
        curl -sSfL --retry 5 --max-time 3600 -o "$z.part" "$UCI_BASE/static/public/$id/$slug.zip" \
            || { rm -f "$z.part"; die "$slug: download failed"; }
        mv "$z.part" "$z"
    fi
    if zipinfo "$z" | grep -q '^l'; then die "$slug: the archive contains symlinks; refusing to unpack it"; fi
    if [ ! -d "$d" ]; then
        rm -rf "$d.part" && mkdir -p "$d.part"
        unzip -q -o "$z" -d "$d.part" >&2 || die "$slug: could not unpack"
        mv "$d.part" "$d"
    fi
    echo "$d"
}

# uci_kdd_fetch -> $UCI_SRC/kdd/{kddcup.data.gz, kddcup.data_10_percent.gz, corrected.gz}
#
# The repository's own copies are gone: the zip carries symlinks instead of files (above), and
# kdd.ics.uci.edu answers 403. What is left are the files as UCI served them until 2025, in the
# Wayback Machine, and scikit-learn's figshare mirror of the two training files. Each file is
# checked against the SHA-1 the Wayback Machine recorded for it - the same digest in every one of
# its captures since 2007 - so whichever copy arrives, it is the original, byte for byte.
UCI_KDD_FILES=(
    "kddcup.data.gz CKDDHDYRRIGM4SP7PN4OJ5X5C34DURUX 5976045"
    "kddcup.data_10_percent.gz XQFNIAN4FDO7L4OZPA4VEG2H3ZCTEJHH 5976042"
    "corrected.gz YSP7DT6NRIBDYKLHLMGS5PXOJKJQFFDI -"
)
uci_sha1_base32() {
    python3 -I -c 'import base64, hashlib, sys; print(base64.b32encode(hashlib.sha1(open(sys.argv[1], "rb").read()).digest()).decode())' "$1"
}
uci_kdd_fetch() {
    local d="$UCI_SRC/kdd" line f sha fig url ok
    mkdir -p "$d"
    for line in "${UCI_KDD_FILES[@]}"; do
        read -r f sha fig <<<"$line"
        [ -s "$d/$f" ] && [ "$(uci_sha1_base32 "$d/$f")" = "$sha" ] && continue
        ok=0
        local urls=("https://web.archive.org/web/2020id_/http://kdd.ics.uci.edu/databases/kddcup99/$f")
        [ "$fig" = - ] || urls+=("https://ndownloader.figshare.com/files/$fig")
        for url in "${urls[@]}"; do
            curl -sSfL --retry 5 --max-time 1800 -o "$d/$f.part" "$url" || continue
            if [ "$(uci_sha1_base32 "$d/$f.part")" = "$sha" ]; then mv "$d/$f.part" "$d/$f"; ok=1; break; fi
            warn "kddcup99: $url is not the original $f"
        done
        rm -f "$d/$f.part"
        [ "$ok" = 1 ] || die "kddcup99: no copy of $f matches its recorded digest"
    done
    echo "$d"
}

# uci_load <table> <expected rows> <clickhouse-local SELECT> [<SELECT> ...]
#
# Stages the output of the SELECTs - one per source file, each its own insert, so each can carry
# its own settings and number its own rows - checks the count and the column names, and swaps it
# in.
#
# The names are checked because Native matches by name and drops what it does not recognise: an
# alias spelled differently from the column would load the table with that column at its default,
# and no count would notice. So each SELECT must produce exactly the table's columns.
uci_load() {
    local t="$1" expected="$2" s want got rows q
    shift 2
    want="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$t'
                      AND default_kind NOT IN ('MATERIALIZED', 'ALIAS')" | LC_ALL=C sort)"
    for q in "$@"; do
        got="$(ch_local --query "DESCRIBE ($q)" --output-format TSV | cut -f1 | LC_ALL=C sort)" \
            || die "$t: the query does not parse"
        if [ "$want" != "$got" ]; then
            diff <(echo "$want") <(echo "$got") >&2 || true
            die "$t: the query's columns are not the table's (< table, > query)"
        fi
    done
    s="$(create_staging "$t")"
    for q in "$@"; do
        ch_insert_local "$s" "$q" || die "$t: the insert failed"
    done
    rows="$(table_rows "$s")"
    if [ "$rows" != "$expected" ]; then
        ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
        die "$t: staged $rows rows, the source documents $expected; not swapping"
    fi
    replace_from_staging "$t" "$s"
    log "$t: $(printf "%'d" "$rows") rows"
}

# Settings for the positional reads. One thread and no parallel parsing, so rowNumberInAllBlocks()
# is the line order of the file - HIGGS, SUSY and Covertype define their splits by position.
# '?' is the repository's missing value; a '?' in a column that is not Nullable fails the parse,
# which is the point - it means a missing value nobody documented.
UCI_SET="max_threads = 1, input_format_parallel_parsing = 0, format_csv_null_representation = '?',
         input_format_csv_skip_trailing_empty_lines = 1, input_format_csv_trim_whitespaces = 1,
         input_format_csv_empty_as_default = 0, input_format_csv_allow_variable_number_of_columns = 0"

# uci_cols <prefix> <from> <to> <type> -> 'c1 Float64, c2 Float64, ...', for a structure argument
uci_cols() { local i out=(); for i in $(seq "$2" "$3"); do out+=("$1$i $4"); done; local IFS=,; echo "${out[*]}"; }
# uci_list <prefix> <from> <to> -> 'c1, c2, ...'
uci_list() { local i out=(); for i in $(seq "$2" "$3"); do out+=("$1$i"); done; local IFS=,; echo "${out[*]}"; }

# uci_first_line <file> <expected> - a header or junk line the loader is about to skip has to be
# the one it expects, or the skip would eat a record.
uci_first_line() {
    local got
    got="$(head -n1 "$1" | tr -d '\r')"
    [ "$got" = "$2" ] || die "$(basename "$1"): first line is '$got', expected '$2'"
}

uci_load_iris() {
    local d; d="$(uci_zip 53 iris)"
    local f q=()
    for f in iris.data bezdekIris.data; do
        q+=("SELECT '$f' AS file, toUInt16(rowNumberInAllBlocks() + 1) AS row, sepal_length, sepal_width, petal_length, petal_width, class
             FROM file('$d/$f', 'CSV', 'sepal_length Float32, sepal_width Float32, petal_length Float32, petal_width Float32, class String')
             SETTINGS $UCI_SET")
    done
    uci_load uci_iris 300 "${q[@]}"
}

uci_load_wine() {
    local d; d="$(uci_zip 109 wine)"
    uci_load uci_wine 178 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, *
        FROM file('$d/wine.data', 'CSV', 'class UInt8, alcohol Float32, malic_acid Float32, ash Float32,
            alcalinity_of_ash Float32, magnesium UInt16, total_phenols Float32, flavanoids Float32,
            nonflavanoid_phenols Float32, proanthocyanins Float32, color_intensity Float32, hue Float32,
            od280_od315_of_diluted_wines Float32, proline UInt16')
        SETTINGS $UCI_SET"
}

uci_load_breast_cancer_wisconsin() {
    local d; d="$(uci_zip 17 breast+cancer+wisconsin+diagnostic)"
    local f s=() m
    for m in mean se worst; do
        for f in radius texture perimeter area smoothness compactness concavity concave_points symmetry fractal_dimension; do
            s+=("${f}_$m Float32")
        done
    done
    uci_load uci_breast_cancer_wisconsin 569 "
        SELECT * FROM file('$d/wdbc.data', 'CSV', 'id UInt32, diagnosis String, $(IFS=,; echo "${s[*]}")')
        SETTINGS $UCI_SET"
}

uci_load_adult() {
    local d; d="$(uci_zip 2 adult)"
    uci_first_line "$d/adult.test" '|1x3 Cross validator'
    local cols="age UInt8, workclass Nullable(String), fnlwgt UInt32, education String, education_num UInt8,
        marital_status String, occupation Nullable(String), relationship String, race String, sex String,
        capital_gain UInt32, capital_loss UInt16, hours_per_week UInt8, native_country Nullable(String), income_raw String"
    local sel="toUInt16(rowNumberInAllBlocks() + 1) AS row, age, workclass, fnlwgt, education, education_num,
        marital_status, occupation, relationship, race, sex, capital_gain, capital_loss, hours_per_week,
        native_country, trimRight(income_raw, '.') AS income, income_raw"
    # The labels are checked too: anything but the two values, with or without the stop, is a
    # parse that went wrong somewhere upstream.
    uci_load uci_adult 48842 \
        "SELECT 'adult.data' AS file, $sel FROM file('$d/adult.data', 'CSV', '$cols')
         WHERE throwIf(income_raw NOT IN ('<=50K', '>50K'), 'unexpected label') = 0 SETTINGS $UCI_SET" \
        "SELECT 'adult.test' AS file, $sel FROM file('$d/adult.test', 'CSV', '$cols')
         WHERE throwIf(income_raw NOT IN ('<=50K.', '>50K.'), 'unexpected label') = 0
         SETTINGS $UCI_SET, input_format_csv_skip_first_lines = 1"
}

uci_load_covertype() {
    local d; d="$(uci_zip 31 covertype)"
    uci_load uci_covertype 581012 "
        SELECT toUInt32(rowNumberInAllBlocks() + 1) AS row,
               c1 AS elevation, c2 AS aspect, c3 AS slope, c4 AS horizontal_distance_to_hydrology,
               c5 AS vertical_distance_to_hydrology, c6 AS horizontal_distance_to_roadways,
               c7 AS hillshade_9am, c8 AS hillshade_noon, c9 AS hillshade_3pm,
               c10 AS horizontal_distance_to_fire_points,
               [$(uci_list c 11 14)] AS wilderness_area_onehot,
               [$(uci_list c 15 54)] AS soil_type_onehot,
               c55 AS cover_type
        FROM file('$d/covtype.data.gz', 'CSV', 'c1 UInt16, c2 UInt16, c3 UInt8, c4 UInt16, c5 Int16, c6 UInt16,
             c7 UInt8, c8 UInt8, c9 UInt8, c10 UInt16, $(uci_cols c 11 55 UInt8)')
        WHERE throwIf(arraySum(wilderness_area_onehot) != 1 OR arraySum(soil_type_onehot) != 1, 'not one-hot') = 0
        SETTINGS $UCI_SET"
}

# HIGGS and SUSY are read as Float64 and stored as Float32, and the read refuses any value that
# does not survive the round trip - the claim that Float32 loses nothing is checked, not assumed.
uci_load_physics() {
    local t="$1" id="$2" slug="$3" csv="$4" n="$5" expected="$6"; shift 6
    local names=("$@") d i sel=() chk=()
    d="$(uci_zip "$id" "$slug")"
    for i in $(seq 1 "$n"); do
        sel+=("toFloat32(c$((i + 1))) AS ${names[$((i - 1))]}")
        chk+=("c$((i + 1))")
    done
    uci_load "$t" "$expected" "
        SELECT toUInt32(rowNumberInAllBlocks() + 1) AS row, toUInt8(c1) AS label, $(IFS=,; echo "${sel[*]}")
        FROM file('$d/$csv', 'CSV', '$(uci_cols c 1 $((n + 1)) Float64)')
        WHERE throwIf(c1 NOT IN (0, 1), 'label is not 0 or 1') = 0
          AND throwIf(NOT arrayAll(v -> toFloat64(toFloat32(v)) = v, [$(IFS=,; echo "${chk[*]}")]), 'a value is not a float32') = 0
        SETTINGS $UCI_SET"
}
uci_load_higgs() {
    uci_load_physics uci_higgs 280 higgs HIGGS.csv.gz 28 11000000 \
        lepton_pt lepton_eta lepton_phi missing_energy_magnitude missing_energy_phi \
        jet_1_pt jet_1_eta jet_1_phi jet_1_btag jet_2_pt jet_2_eta jet_2_phi jet_2_btag \
        jet_3_pt jet_3_eta jet_3_phi jet_3_btag jet_4_pt jet_4_eta jet_4_phi jet_4_btag \
        m_jj m_jjj m_lv m_jlv m_bb m_wbb m_wwbb
}
uci_load_susy() {
    uci_load_physics uci_susy 279 susy SUSY.csv.gz 18 5000000 \
        lepton_1_pt lepton_1_eta lepton_1_phi lepton_2_pt lepton_2_eta lepton_2_phi \
        missing_energy_magnitude missing_energy_phi met_rel axial_met m_r m_tr_2 r mt2 \
        s_r m_delta_r dphi_r_b cos_theta_r1
}

# training_attack_types, as the repository's kddcup99 zip has it - the one file of that zip that
# is still a file. The attacks only the test set has are deliberately not in it.
UCI_KDD_CATEGORIES="'back', 'dos', 'buffer_overflow', 'u2r', 'ftp_write', 'r2l', 'guess_passwd', 'r2l',
    'imap', 'r2l', 'ipsweep', 'probe', 'land', 'dos', 'loadmodule', 'u2r',
    'multihop', 'r2l', 'neptune', 'dos', 'nmap', 'probe', 'perl', 'u2r',
    'phf', 'r2l', 'pod', 'dos', 'portsweep', 'probe', 'rootkit', 'u2r',
    'satan', 'probe', 'smurf', 'dos', 'spy', 'r2l', 'teardrop', 'dos',
    'warezclient', 'r2l', 'warezmaster', 'r2l', 'normal', 'normal'"
uci_load_kddcup99() {
    local d f q=() n
    d="$(uci_kdd_fetch)"
    local cols="duration UInt32, protocol_type String, service String, flag String, src_bytes UInt64, dst_bytes UInt64,
        land UInt8, wrong_fragment UInt8, urgent UInt8, hot UInt16, num_failed_logins UInt8, logged_in UInt8,
        num_compromised UInt16, root_shell UInt8, su_attempted UInt8, num_root UInt16, num_file_creations UInt16,
        num_shells UInt8, num_access_files UInt8, num_outbound_cmds UInt8, is_host_login UInt8, is_guest_login UInt8,
        count UInt16, srv_count UInt16, serror_rate Float32, srv_serror_rate Float32, rerror_rate Float32,
        srv_rerror_rate Float32, same_srv_rate Float32, diff_srv_rate Float32, srv_diff_host_rate Float32,
        dst_host_count UInt16, dst_host_srv_count UInt16, dst_host_same_srv_rate Float32, dst_host_diff_srv_rate Float32,
        dst_host_same_src_port_rate Float32, dst_host_srv_diff_host_rate Float32, dst_host_serror_rate Float32,
        dst_host_srv_serror_rate Float32, dst_host_rerror_rate Float32, dst_host_srv_rerror_rate Float32, label_raw String"
    for f in kddcup.data kddcup.data_10_percent corrected; do
        q+=("SELECT '$f' AS file, toUInt32(rowNumberInAllBlocks() + 1) AS row, * EXCEPT label_raw,
                    trimRight(label_raw, '.') AS label,
                    map($UCI_KDD_CATEGORIES)[label] AS attack_category
             FROM file('$d/$f.gz', 'CSV', '$cols')
             WHERE throwIf(NOT endsWith(label_raw, '.'), 'label without its full stop') = 0
             SETTINGS $UCI_SET")
    done
    uci_load uci_kddcup99 $((4898431 + 494021 + 311029)) "${q[@]}"
}

uci_load_mushroom() {
    local d; d="$(uci_zip 73 mushroom)"
    local c="class String, cap_shape String, cap_surface String, cap_color String, bruises String, odor String,
        gill_attachment String, gill_spacing String, gill_size String, gill_color String, stalk_shape String,
        stalk_root Nullable(String), stalk_surface_above_ring String, stalk_surface_below_ring String,
        stalk_color_above_ring String, stalk_color_below_ring String, veil_type String, veil_color String,
        ring_number String, ring_type String, spore_print_color String, population String, habitat String"
    uci_load uci_mushroom 8124 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/agaricus-lepiota.data', 'CSV', '$c')
        SETTINGS $UCI_SET"
}

uci_load_spambase() {
    local d; d="$(uci_zip 94 spambase)"
    local w=() x
    for x in make address all 3d our over remove internet order mail receive will people report addresses \
             free business email you credit your font 000 money hp hpl george 650 lab labs telnet 857 data \
             415 85 technology 1999 parts pm direct cs meeting original project re edu table conference; do
        w+=("word_freq_$x Float32")
    done
    for x in semicolon parenthesis bracket exclamation dollar hash; do w+=("char_freq_$x Float32"); done
    w+=("capital_run_length_average Float32" "capital_run_length_longest UInt16" "capital_run_length_total UInt16" "is_spam UInt8")
    uci_load uci_spambase 4601 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/spambase.data', 'CSV', '$(IFS=,; echo "${w[*]}")')
        SETTINGS $UCI_SET"
}

uci_load_letter_recognition() {
    local d; d="$(uci_zip 59 letter+recognition)"
    uci_load uci_letter_recognition 20000 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/letter-recognition.data', 'CSV',
            'letter String, x_box UInt8, y_box UInt8, width UInt8, high UInt8, onpix UInt8, x_bar UInt8, y_bar UInt8,
             x2bar UInt8, y2bar UInt8, xybar UInt8, x2ybr UInt8, xy2br UInt8, x_ege UInt8, xegvy UInt8, y_ege UInt8, yegvx UInt8')
        SETTINGS $UCI_SET"
}

uci_load_abalone() {
    local d; d="$(uci_zip 1 abalone)"
    uci_load uci_abalone 4177 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/abalone.data', 'CSV',
            'sex String, length Float32, diameter Float32, height Float32, whole_weight Float32,
             shucked_weight Float32, viscera_weight Float32, shell_weight Float32, rings UInt8')
        SETTINGS $UCI_SET"
}

uci_load_car_evaluation() {
    local d; d="$(uci_zip 19 car+evaluation)"
    uci_load uci_car_evaluation 1728 "
        SELECT toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/car.data', 'CSV',
            'buying String, maint String, doors String, persons String, lug_boot String, safety String, class String')
        SETTINGS $UCI_SET"
}

uci_load_wine_quality() {
    local d c q=()
    d="$(uci_zip 186 wine+quality)"
    for c in red white; do
        uci_first_line "$d/winequality-$c.csv" '"fixed acidity";"volatile acidity";"citric acid";"residual sugar";"chlorides";"free sulfur dioxide";"total sulfur dioxide";"density";"pH";"sulphates";"alcohol";"quality"'
        q+=("SELECT '$c' AS color, toUInt16(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/winequality-$c.csv', 'CSV',
                'fixed_acidity Float32, volatile_acidity Float32, citric_acid Float32, residual_sugar Float32, chlorides Float32,
                 free_sulfur_dioxide Float32, total_sulfur_dioxide Float32, density Float32, ph Float32, sulphates Float32,
                 alcohol Float32, quality UInt8')
             SETTINGS $UCI_SET, format_csv_delimiter = ';', input_format_csv_skip_first_lines = 1")
    done
    uci_load uci_wine_quality $((1599 + 4898)) "${q[@]}"
}

# bank.zip and bank-additional.zip are zips inside the dataset's zip.
uci_bank_unpack() {
    local d="$1" z
    for z in bank bank-additional; do
        [ -d "$d/$z" ] && continue
        if zipinfo "$d/$z.zip" | grep -q '^l'; then die "$z.zip contains symlinks"; fi
        rm -rf "$d/$z.part" && mkdir -p "$d/$z.part" && unzip -q -o "$d/$z.zip" -d "$d/$z.part" >&2 && mv "$d/$z.part" "$d/$z"
    done
}
uci_load_bank_marketing() {
    local d f q=()
    d="$(uci_zip 222 bank+marketing)"
    uci_bank_unpack "$d"
    for f in bank-full.csv bank.csv; do
        uci_first_line "$d/bank/$f" '"age";"job";"marital";"education";"default";"balance";"housing";"loan";"contact";"day";"month";"duration";"campaign";"pdays";"previous";"poutcome";"y"'
        q+=("SELECT '$f' AS file, toUInt32(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/bank/$f', 'CSV',
                'age UInt8, job String, marital String, education String, default String, balance Int32, housing String,
                 loan String, contact String, day UInt8, month String, duration UInt16, campaign UInt8, pdays Int16,
                 previous UInt16, poutcome String, y String')
             SETTINGS $UCI_SET, format_csv_delimiter = ';', input_format_csv_skip_first_lines = 1")
    done
    uci_load uci_bank_marketing $((45211 + 4521)) "${q[@]}"

    q=()
    for f in bank-additional-full.csv bank-additional.csv; do
        uci_first_line "$d/bank-additional/bank-additional/$f" '"age";"job";"marital";"education";"default";"housing";"loan";"contact";"month";"day_of_week";"duration";"campaign";"pdays";"previous";"poutcome";"emp.var.rate";"cons.price.idx";"cons.conf.idx";"euribor3m";"nr.employed";"y"'
        q+=("SELECT '$f' AS file, toUInt32(rowNumberInAllBlocks() + 1) AS row, * FROM file('$d/bank-additional/bank-additional/$f', 'CSV',
                'age UInt8, job String, marital String, education String, default String, housing String, loan String,
                 contact String, month String, day_of_week String, duration UInt16, campaign UInt8, pdays UInt16,
                 previous UInt8, poutcome String, emp_var_rate Float32, cons_price_idx Float32, cons_conf_idx Float32,
                 euribor3m Float32, nr_employed Float32, y String')
             SETTINGS $UCI_SET, format_csv_delimiter = ';', input_format_csv_skip_first_lines = 1")
    done
    uci_load uci_bank_marketing_additional $((41188 + 4119)) "${q[@]}"
}

uci_load_poker_hand() {
    local d f q=()
    d="$(uci_zip 158 poker+hand)"
    for f in poker-hand-training-true.data poker-hand-testing.data; do
        q+=("SELECT '$f' AS file, toUInt32(rowNumberInAllBlocks() + 1) AS row,
                    [s1, s2, s3, s4, s5] AS suits, [c1, c2, c3, c4, c5] AS ranks, hand
             FROM file('$d/$f', 'CSV', 's1 UInt8, c1 UInt8, s2 UInt8, c2 UInt8, s3 UInt8, c3 UInt8, s4 UInt8, c4 UInt8, s5 UInt8, c5 UInt8, hand UInt8')
             SETTINGS $UCI_SET")
    done
    uci_load uci_poker_hand $((25010 + 1000000)) "${q[@]}"
}

uci_load_optical_handwriting() {
    local d f q=()
    d="$(uci_zip 80 "optical+recognition+of+handwritten+digits")"
    for f in tra tes; do
        q+=("SELECT 'optdigits.$f' AS file, toUInt16(rowNumberInAllBlocks() + 1) AS row, [$(uci_list p 1 64)] AS pixels, digit
             FROM file('$d/optdigits.$f', 'CSV', '$(uci_cols p 1 64 UInt8), digit UInt8')
             SETTINGS $UCI_SET")
    done
    uci_load uci_optical_handwriting $((3823 + 1797)) "${q[@]}"
}

uci_load_pen_handwriting() {
    local d f q=()
    d="$(uci_zip 81 "pen+based+recognition+of+handwritten+digits")"
    for f in tra tes; do
        q+=("SELECT 'pendigits.$f' AS file, toUInt16(rowNumberInAllBlocks() + 1) AS row,
                    [x1, x2, x3, x4, x5, x6, x7, x8] AS x, [y1, y2, y3, y4, y5, y6, y7, y8] AS y, digit
             FROM file('$d/pendigits.$f', 'CSV',
                 'x1 UInt8, y1 UInt8, x2 UInt8, y2 UInt8, x3 UInt8, y3 UInt8, x4 UInt8, y4 UInt8,
                  x5 UInt8, y5 UInt8, x6 UInt8, y6 UInt8, x7 UInt8, y7 UInt8, x8 UInt8, y8 UInt8, digit UInt8')
             SETTINGS $UCI_SET")
    done
    uci_load uci_pen_handwriting $((7494 + 3498)) "${q[@]}"
}

# Auto MPG is whitespace-separated, with the car's name quoted after a tab, so each line is
# parsed here: eight numbers and a name, or the load fails. '?' and 'NA' are the files' two
# spellings of missing; any other value that is not a number fails the cast.
uci_load_auto_mpg() {
    local d f q=() num
    d="$(uci_zip 9 auto+mpg)"
    num() { echo "if(f[$1] IN ('?', 'NA'), NULL, toFloat32(f[$1]))"; }
    for f in auto-mpg.data auto-mpg.data-original; do
        q+=("SELECT '$f' AS file, toUInt16(rowNumberInAllBlocks() + 1) AS row,
                    $(num 1) AS mpg, toUInt8(toFloat32(f[2])) AS cylinders, toFloat32(f[3]) AS displacement,
                    $(num 4) AS horsepower, toFloat32(f[5]) AS weight, toFloat32(f[6]) AS acceleration,
                    toUInt8(toFloat32(f[7])) AS model_year, toUInt8(toFloat32(f[8])) AS origin, car_name
             FROM (SELECT arrayFilter(x -> x != '', splitByRegexp('[ \\\\t]+', extract(line, '^([^\"]*)'))) AS f,
                          extract(line, '\"(.*)\"') AS car_name
                   FROM file('$d/$f', 'LineAsString', 'line String')
                   WHERE throwIf(length(f) != 8 OR car_name = '', 'not eight numbers and a name') = 0)
             SETTINGS $UCI_SET")
    done
    uci_load uci_auto_mpg $((398 + 406)) "${q[@]}"
}

uci_load_heart_disease() {
    local d s q=() n
    d="$(uci_zip 45 heart+disease)"
    local c="age Nullable(Float32), sex Nullable(Float32), cp Nullable(Float32), trestbps Nullable(Float32),
        chol Nullable(Float32), fbs Nullable(Float32), restecg Nullable(Float32), thalach Nullable(Float32),
        exang Nullable(Float32), oldpeak Nullable(Float32), slope Nullable(Float32), ca Nullable(Float32),
        thal Nullable(Float32), num UInt8"
    for s in cleveland hungarian switzerland va; do
        q+=("SELECT '$s' AS site, toUInt16(rowNumberInAllBlocks() + 1) AS row, *
             FROM file('$d/processed.$s.data', 'CSV', '$c') SETTINGS $UCI_SET")
    done
    uci_load uci_heart_disease $((303 + 294 + 123 + 200)) "${q[@]}"
}

# The catalogue. catalog.py caches what it fetches under $WORK_DIR/catalog, so a second run asks
# the repository for nothing it already has; UCI_CATALOG_REFRESH=1 starts from scratch.
uci_load_datasets() {
    local cache="$WORK_DIR/catalog" out="$WORK_DIR/uci_datasets.jsonl" n
    [ "${UCI_CATALOG_REFRESH:-0}" != 1 ] || rm -rf "$cache"
    n="$(python3 -I "$DATASET_DIR/catalog.py" "$cache" "$out")" || die "uci_datasets: the catalogue could not be read"
    uci_load uci_datasets "$n" "
        SELECT * FROM file('$out', 'JSONEachRow', '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ')
            FROM (SELECT name, type FROM system.columns WHERE database = '$DB' AND table = 'uci_datasets' ORDER BY position)")')
        SETTINGS input_format_json_defaults_for_missing_elements_in_named_tuple = 0, input_format_skip_unknown_fields = 0"
}

# Every table, in the order populate loads them; UCI_TABLES narrows it, for testing.
UCI_TABLES="${UCI_TABLES:-datasets iris wine breast_cancer_wisconsin adult covertype higgs susy kddcup99 mushroom spambase letter_recognition abalone car_evaluation wine_quality bank_marketing poker_hand optical_handwriting pen_handwriting auto_mpg heart_disease}"

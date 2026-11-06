/* PostgreSQL COPY CSV to ClickHouse TSV, keeping only the columns asked for.
 *
 *     bzcat opinions.csv.bz2 | pgcsv2tsv 1,2,22 > three-columns.tsv
 *
 * CourtListener's bulk files are written by `COPY TO ... WITH (FORMAT csv, ESCAPE '\')`,
 * and that escape is the problem: standard CSV doubles an embedded quote and Postgres here
 * backslashes it, so a `\"` inside an opinion closes the field as far as any ordinary CSV
 * reader is concerned and the rest of the row lands in the wrong columns. ClickHouse has no
 * setting for it. This reads the Postgres dialect directly and writes TSV, which has one
 * escaping rule and no quoting at all.
 *
 * Two details that matter:
 *
 *   - An unquoted empty field is NULL in Postgres CSV and a quoted empty one is the empty
 *     string. That distinction is kept: NULL becomes \N. Load with
 *     input_format_null_as_default = 1 and a non-nullable column will take its default.
 *   - Column indices are 1-based and are emitted in the order given, so the caller chooses
 *     both the subset and the order. A row whose field count does not match the header is
 *     counted and skipped rather than silently misaligned.
 *
 * Prints `rows=... skipped=...` to stderr at the end.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *buf;               /* the current row, fields laid end to end */
static size_t cap, len;
static size_t *off, *flen;      /* where each field starts and how long it is */
static int   *isnull;
static size_t fcap, nf;

static int *want; static size_t nwant;
static long long nrows, nskipped;
static size_t ncols;            /* from the header */

static void grow(size_t need) {
    if (len + need <= cap) return;
    while (cap < len + need) cap = cap ? cap * 2 : (1 << 20);
    buf = realloc(buf, cap);
    if (!buf) { fputs("pgcsv2tsv: out of memory\n", stderr); exit(1); }
}

static void field_begin(void) {
    if (nf == fcap) {
        fcap = fcap ? fcap * 2 : 64;
        off = realloc(off, fcap * sizeof *off);
        flen = realloc(flen, fcap * sizeof *flen);
        isnull = realloc(isnull, fcap * sizeof *isnull);
        if (!off || !flen || !isnull) { fputs("pgcsv2tsv: out of memory\n", stderr); exit(1); }
    }
    off[nf] = len; flen[nf] = 0; isnull[nf] = 0;
}

static void put(char c) { grow(1); buf[len++] = c; flen[nf]++; }

static void emit_row(void) {
    if (ncols && nf != ncols) { nskipped++; return; }
    for (size_t i = 0; i < nwant; i++) {
        if (i) putchar_unlocked('\t');
        int c = want[i] - 1;
        if (c < 0 || (size_t)c >= nf) { fputs("\\N", stdout); continue; }
        if (isnull[c]) { fputs("\\N", stdout); continue; }
        const char *p = buf + off[c];
        for (size_t k = 0; k < flen[c]; k++) {
            switch (p[k]) {
            case '\\': fputs("\\\\", stdout); break;
            case '\t': fputs("\\t", stdout); break;
            case '\n': fputs("\\n", stdout); break;
            case '\r': fputs("\\r", stdout); break;
            default: putchar_unlocked(p[k]);
            }
        }
    }
    putchar_unlocked('\n');
    nrows++;
}

int main(int argc, char **argv) {
    if (argc != 2) { fputs("usage: pgcsv2tsv <1-based,column,indices>\n", stderr); return 2; }
    for (char *s = argv[1]; *s; ) {
        want = realloc(want, (nwant + 1) * sizeof *want);
        want[nwant++] = (int)strtol(s, &s, 10);
        if (*s == ',') s++;
    }
    setvbuf(stdout, malloc(1 << 22), _IOFBF, 1 << 22);
    static char in[1 << 20];
    size_t got, pos = 0;
    int inquote = 0, quoted = 0, started = 0, header = 1, esc = 0;

    field_begin();
    while ((got = fread(in, 1, sizeof in, stdin)) > 0) {
        for (pos = 0; pos < got; pos++) {
            char c = in[pos];
            if (esc) { put(c); esc = 0; continue; }
            if (inquote) {
                if (c == '\\') { esc = 1; }
                else if (c == '"') { inquote = 0; }   /* a doubled quote reopens below */
                else put(c);
                continue;
            }
            if (c == '"') {
                if (quoted && started) { put('"'); inquote = 1; }  /* the "" form */
                else { inquote = 1; quoted = 1; started = 1; }
                continue;
            }
            if (c == ',') {
                if (!quoted && flen[nf] == 0) isnull[nf] = 1;
                nf++; field_begin(); quoted = 0; started = 0;
                continue;
            }
            if (c == '\n') {
                if (!quoted && flen[nf] == 0) isnull[nf] = 1;
                nf++;
                if (header) { ncols = nf; header = 0; }
                else emit_row();
                len = 0; nf = 0; field_begin(); quoted = 0; started = 0;
                continue;
            }
            if (c == '\r') continue;
            put(c); started = 1;
        }
    }
    if (nf > 0 || flen[nf] > 0) {
        if (!quoted && flen[nf] == 0) isnull[nf] = 1;
        nf++;
        if (!header) emit_row();
    }
    fflush(stdout);
    fprintf(stderr, "rows=%lld skipped=%lld\n", nrows, nskipped);
    return 0;
}

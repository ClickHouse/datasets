// gbk2tsv - GenBank / GenPept flat files (GenBank release .seq, RefSeq .gbff and .gpff) to
// TabSeparated, one record per row, one column per top-level keyword, field parsing left to SQL.
//
//   gbk2tsv LOCUS DEFINITION ACCESSION VERSION DBLINK KEYWORDS SOURCE REFERENCE COMMENT FEATURES
//
// A record runs from LOCUS to "//". Top-level keywords start in column 1; everything indented
// below one belongs to it. For each keyword named on the command line this prints one column with
// the text of that keyword's blocks in the record (the keyword itself dropped). Lines are joined so
// that each column has one logical item per line, which SQL then splits on '\n' (written escaped):
//
//   - a continuation line (indented 12) is a wrapped line: joined to the previous with a space -
//     except under CONTIG and DBSOURCE, where wrapping happens inside a join(...) expression and
//     the parts are joined with nothing, and under SOURCE, COMMENT and DBLINK, where line breaks carry
//     meaning (organism name vs lineage; structured comments; one database per line) and are kept;
//   - a sub-keyword line (indented less: ORGANISM, AUTHORS, TITLE, JOURNAL, PUBMED ...) starts a
//     new line, as does every REFERENCE block;
//   - under FEATURES, each feature becomes one line "<key> <location>" and each /qualifier its own
//     line, with wrapped values rejoined - with nothing for /translation and a wrapped location,
//     with a space otherwise. A qualifier line that starts with '/' while a quoted value is still
//     open is a continuation, not a new qualifier.
//
// The final column is the sequence: the lines after ORIGIN with position numbers and spaces
// removed, case unchanged. CON records (CONTIG instead of ORIGIN) get an empty sequence. Anything
// before the first LOCUS - a release file's header - is skipped. The record count goes to stderr.
//
// Why C: GenBank's release is 3.7 TiB of gzip and RefSeq ~800 GB; grouping and unwrapping lines
// has to keep up with the decompressor, and it is the part SQL (RE2, no lookahead) cannot do well.
//
// Build: cc -O2 -o gbk2tsv gbk2tsv.c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAXCOL 64

static char inbuf[1 << 22], outbuf[1 << 22];

typedef struct { char *p; size_t n, cap; } buf_t;

static void buf_add(buf_t *b, const char *s, size_t n) {
    if (b->n + n + 1 > b->cap) {
        b->cap = (b->n + n + 1) * 2;
        b->p = realloc(b->p, b->cap);
        if (!b->p) { perror("gbk2tsv"); exit(1); }
    }
    memcpy(b->p + b->n, s, n);
    b->n += n;
}

static void put_escaped(const char *s, size_t n) {
    for (size_t i = 0; i < n; i++) {
        char c = s[i];
        if (c == '\\') fputs("\\\\", stdout);
        else if (c == '\t') fputs("\\t", stdout);
        else if (c == '\n') fputs("\\n", stdout);
        else if (c == '\r') ;
        else putchar_unlocked(c);
    }
}

enum { J_SPACE, J_NONE, J_NEWLINE };

int main(int argc, char **argv) {
    if (argc < 2 || argc - 1 > MAXCOL) { fprintf(stderr, "usage: gbk2tsv KEYWORD... < file\n"); return 2; }
    int ncol = argc - 1;
    char **kw = argv + 1;
    size_t kwlen[MAXCOL];
    int join[MAXCOL], features_col = -1;
    for (int i = 0; i < ncol; i++) {
        kwlen[i] = strlen(kw[i]);
        join[i] = J_SPACE;
        if (!strcmp(kw[i], "FEATURES")) features_col = i;
        if (!strcmp(kw[i], "CONTIG") || !strcmp(kw[i], "DBSOURCE")) join[i] = J_NONE;
        if (!strcmp(kw[i], "SOURCE") || !strcmp(kw[i], "COMMENT") || !strcmp(kw[i], "DBLINK")) join[i] = J_NEWLINE;
    }
    setvbuf(stdin, inbuf, _IOFBF, sizeof inbuf);
    setvbuf(stdout, outbuf, _IOFBF, sizeof outbuf);

    buf_t cols[MAXCOL] = {{0}}, seq = {0};
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    int cur = -1, in_seq = 0, open = 0, started = 0;
    // FEATURES state: are we in a location (before the first qualifier) or in a qualifier, is the
    // qualifier /translation, and is a quoted value open?
    int f_in_loc = 0, f_translation = 0, f_quote_open = 0, f_any = 0;
    unsigned long long records = 0, lineno = 0;

    while ((len = getline(&line, &cap, stdin)) != -1) {
        lineno++;
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) len--;
        if (!started) {
            if (len >= 5 && memcmp(line, "LOCUS", 5) == 0) started = 1;
            else continue;
        }
        if (len >= 2 && line[0] == '/' && line[1] == '/') {
            if (open) {
                for (int i = 0; i < ncol; i++) {
                    put_escaped(cols[i].p ? cols[i].p : "", cols[i].n);
                    putchar_unlocked('\t');
                    cols[i].n = 0;
                }
                if (seq.n) fwrite_unlocked(seq.p, 1, seq.n, stdout);
                putchar_unlocked('\n');
                seq.n = 0;
                records++;
            }
            open = 0; in_seq = 0; cur = -1; f_any = 0;
            continue;
        }
        if (len == 0) continue;
        open = 1;

        if (line[0] != ' ') {
            size_t w = 0;
            while (w < (size_t)len && line[w] != ' ') w++;
            in_seq = (w == 6 && memcmp(line, "ORIGIN", 6) == 0);
            cur = -1;
            for (int i = 0; i < ncol; i++)
                if (kwlen[i] == w && memcmp(line, kw[i], w) == 0) { cur = i; break; }
            if (cur >= 0 && cur != features_col) {
                size_t s = w;
                while (s < (size_t)len && line[s] == ' ') s++;
                if (cols[cur].n) buf_add(&cols[cur], "\n", 1);
                buf_add(&cols[cur], line + s, len - s);
            }
            continue;
        }
        if (in_seq) {
            for (ssize_t i = 0; i < len; i++) {
                char c = line[i];
                if (c != ' ' && (c < '0' || c > '9')) buf_add(&seq, &c, 1);
            }
            continue;
        }
        if (cur < 0) continue;

        size_t ind = 0;
        while (ind < (size_t)len && line[ind] == ' ') ind++;
        const char *t = line + ind;
        size_t tn = len - ind;

        if (cur == features_col) {
            buf_t *b = &cols[cur];
            if (ind < 21 && !f_quote_open) {
                // A new feature: "<key> <location>", key at indent 5.
                if (f_any) buf_add(b, "\n", 1);
                size_t k = 0;
                while (k < tn && t[k] != ' ') k++;
                buf_add(b, t, k);
                buf_add(b, " ", 1);
                size_t l = k;
                while (l < tn && t[l] == ' ') l++;
                buf_add(b, t + l, tn - l);
                f_in_loc = 1; f_translation = 0; f_any = 1;
            } else if (t[0] == '/' && !f_quote_open) {
                buf_add(b, "\n", 1);
                buf_add(b, t, tn);
                f_in_loc = 0;
                f_translation = (tn >= 13 && memcmp(t, "/translation=", 13) == 0);
                for (size_t i = 0; i < tn; i++) if (t[i] == '"') f_quote_open = !f_quote_open;
            } else {
                // A wrapped line of the location or of a qualifier's value.
                if (!(f_in_loc || f_translation)) buf_add(b, " ", 1);
                buf_add(b, t, tn);
                for (size_t i = 0; i < tn; i++) if (t[i] == '"') f_quote_open = !f_quote_open;
            }
            continue;
        }

        if (ind >= 12) {
            if (join[cur] == J_NEWLINE) buf_add(&cols[cur], "\n", 1);
            else if (join[cur] == J_SPACE) buf_add(&cols[cur], " ", 1);
            buf_add(&cols[cur], t, tn);
        } else {
            buf_add(&cols[cur], "\n", 1);   // a sub-keyword line
            buf_add(&cols[cur], t, tn);
        }
    }
    if (open) { fprintf(stderr, "gbk2tsv: input ended inside a record at line %llu\n", lineno); return 3; }
    if (fflush(stdout) != 0 || ferror(stdout)) { perror("gbk2tsv: write"); return 1; }
    if (ferror(stdin)) { perror("gbk2tsv: read"); return 1; }
    fprintf(stderr, "gbk2tsv: %llu records\n", records);
    return 0;
}

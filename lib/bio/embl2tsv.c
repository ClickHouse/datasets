// embl2tsv - EMBL-style flat files (UniProtKB .dat, ENA/EMBL .dat) to TabSeparated, one record
// per row, one column per line code, with all real parsing left to SQL.
//
//     embl2tsv ID AC DT DE GN OS OG OC OX OH CC DR PE KW FT < uniprot_sprot.dat > out.tsv
//
// Every line of these formats is a two-letter code, three spaces, and a payload; a record ends
// with "//". For each record this prints one column per code named on the command line, holding
// the payloads of all that record's lines with that code, in order, joined by '\n' (written
// TSV-escaped as the two characters \n). The final column is the sequence: the lines after "SQ",
// which begin with spaces, with all whitespace removed. Codes not named are dropped. A one-letter
// code collects every line starting with that letter, prefix kept - "R" gives the whole reference
// block (RN RP RC RX RG RA RT RL) as one column. Codes are matched in the order given, so list
// two-letter codes before a one-letter code that would also match them.
//
// Why not parse fields here: each code has its own grammar (DE's nested RecName/AltName blocks,
// DR's semicolon lists, FT's qualifiers), and SQL - splitByChar, extractAll, regexps - says what is
// being extracted where a reader can see it. This only does the part SQL cannot: grouping
// physical lines into records at the speed of the decompressor.
//
// Build: cc -O2 -o embl2tsv embl2tsv.c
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
        if (!b->p) { perror("embl2tsv"); exit(1); }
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

int main(int argc, char **argv) {
    if (argc < 2 || argc - 1 > MAXCOL) {
        fprintf(stderr, "usage: embl2tsv CODE... < file.dat\n");
        return 2;
    }
    int ncol = argc - 1;
    char codes[MAXCOL][3];
    for (int i = 0; i < ncol; i++) {
        if (strlen(argv[i + 1]) > 2) { fprintf(stderr, "embl2tsv: bad code %s\n", argv[i + 1]); return 2; }
        strncpy(codes[i], argv[i + 1], 3);
    }
    setvbuf(stdin, inbuf, _IOFBF, sizeof inbuf);
    setvbuf(stdout, outbuf, _IOFBF, sizeof outbuf);

    buf_t cols[MAXCOL] = {{0}}, seq = {0};
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    int in_seq = 0, open = 0;
    unsigned long long records = 0, lineno = 0;

    while ((len = getline(&line, &cap, stdin)) != -1) {
        lineno++;
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) len--;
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
            in_seq = 0; open = 0;
            continue;
        }
        if (len == 0) continue;
        open = 1;
        if (in_seq && line[0] == ' ') {
            for (ssize_t i = 0; i < len; i++)
                if (line[i] != ' ' && line[i] != '\t') buf_add(&seq, line + i, 1);
            continue;
        }
        in_seq = 0;
        if (len >= 2 && line[0] == 'S' && line[1] == 'Q') in_seq = 1;
        // The payload starts at column 6 ("XX   payload"); shorter lines have none.
        const char *payload = len > 5 ? line + 5 : "";
        size_t pn = len > 5 ? (size_t)len - 5 : 0;
        for (int i = 0; i < ncol; i++) {
            // A one-letter code takes every line starting with that letter (R: RN RP RC RX RG RA RT
            // RL), each kept with its own two-letter prefix so the group can be split again.
            int match = (codes[i][1] == 0) ? (line[0] == codes[i][0])
                                           : (line[0] == codes[i][0] && line[1] == codes[i][1]);
            if (match) {
                if (cols[i].n) buf_add(&cols[i], "\n", 1);
                if (codes[i][1] == 0) buf_add(&cols[i], line, 2), buf_add(&cols[i], " ", 1);
                buf_add(&cols[i], payload, pn);
                break;
            }
        }
    }
    if (open) { fprintf(stderr, "embl2tsv: input ended inside a record at line %llu\n", lineno); return 3; }
    if (fflush(stdout) != 0 || ferror(stdout)) { perror("embl2tsv: write"); return 1; }
    if (ferror(stdin)) { perror("embl2tsv: read"); return 1; }
    fprintf(stderr, "embl2tsv: %llu records\n", records);
    return 0;
}

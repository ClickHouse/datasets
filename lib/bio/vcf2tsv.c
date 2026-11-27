// vcf2tsv - a sites VCF on stdin to TabSeparated on stdout, INFO split into one column per field.
//
//     zcat x.vcf.bgz | vcf2tsv fields.txt > x.tsv
//
// fields.txt lists INFO field IDs, one per line, in the order the columns should come out. Each
// output row is the first seven VCF columns (CHROM POS ID REF ALT QUAL FILTER) followed by one
// column per listed field: the field's value as written, empty when the record does not have it;
// for a Flag, 1 when present and 0 when not (a field is a flag when it appears without '=').
// INFO fields not in the list are dropped - that is how a field is left out on purpose - and the
// count of records that carried an unknown field is reported, so a loader can tell a new field
// from a deliberate omission. The sample columns of a VCF with genotypes are ignored.
//
// Header lines are skipped; the record count goes to stderr as "vcf2tsv: N records". Values are
// TSV-escaped (backslash, tab), so the output is read as TSV, not TSVRaw.
//
// Why C: gnomAD's INFO has up to 664 fields per record and a billion records. Looking each field up
// by name in SQL is a linear scan per field per row; a hash table here keeps the parse at the speed
// of the decompressor.
//
// Build: cc -O2 -o vcf2tsv vcf2tsv.c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define HSIZE 4096

static char inbuf[1 << 22], outbuf[1 << 22];
static char *names[HSIZE];
static int idx[HSIZE];
static int nfields;
static char **fieldname;

static unsigned hash(const char *s, size_t n) {
    unsigned h = 2166136261u;
    for (size_t i = 0; i < n; i++) h = (h ^ (unsigned char)s[i]) * 16777619u;
    return h;
}

static int lookup(const char *s, size_t n) {
    unsigned h = hash(s, n) & (HSIZE - 1);
    while (names[h]) {
        if (strlen(names[h]) == n && memcmp(names[h], s, n) == 0) return idx[h];
        h = (h + 1) & (HSIZE - 1);
    }
    return -1;
}

static void put_escaped(const char *s, size_t n) {
    for (size_t i = 0; i < n; i++) {
        char c = s[i];
        if (c == '\\') fputs("\\\\", stdout);
        else if (c == '\t') fputs("\\t", stdout);
        else putchar_unlocked(c);
    }
}

int main(int argc, char **argv) {
    if (argc != 2 && argc != 3) { fprintf(stderr, "usage: vcf2tsv fields.txt [samples-out.txt] < file.vcf\n"); return 2; }
    FILE *ff = fopen(argv[1], "r");
    if (!ff) { perror(argv[1]); return 2; }
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    fieldname = calloc(HSIZE, sizeof(char *));
    while ((len = getline(&line, &cap, ff)) != -1) {
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r' || line[len - 1] == ' ')) line[--len] = 0;
        if (len == 0) continue;
        if (nfields >= HSIZE / 2) { fprintf(stderr, "vcf2tsv: too many fields\n"); return 2; }
        if (lookup(line, len) >= 0) { fprintf(stderr, "vcf2tsv: field %s listed twice\n", line); return 2; }
        unsigned h = hash(line, len) & (HSIZE - 1);
        while (names[h]) h = (h + 1) & (HSIZE - 1);
        names[h] = strdup(line);
        idx[h] = nfields;
        fieldname[nfields++] = names[h];
    }
    fclose(ff);

    setvbuf(stdin, inbuf, _IOFBF, sizeof inbuf);
    setvbuf(stdout, outbuf, _IOFBF, sizeof outbuf);
    const char **val = calloc(nfields, sizeof(char *));
    size_t *vlen = calloc(nfields, sizeof(size_t));
    char *isflag = calloc(nfields, 1);
    unsigned long long records = 0, with_unknown = 0, lineno = 0;

    // Genotype mode (a second argument): the sample names go to that file, and every record gets
    // three more columns - the 0-based indexes of the samples whose first allele is not the
    // reference, of those whose second allele is not, and of those with a missing call - each a
    // comma-separated list. A sparse form: most samples carry the reference at most sites.
    FILE *samples_out = NULL;
    if (argc == 3) { samples_out = fopen(argv[2], "w"); if (!samples_out) { perror(argv[2]); return 2; } }
    char *gtbuf[3] = {0}; size_t gtcap[3] = {0}, gtn[3];

    while ((len = getline(&line, &cap, stdin)) != -1) {
        lineno++;
        if (len > 0 && line[0] == '#') {
            if (samples_out && len > 6 && memcmp(line, "#CHROM", 6) == 0) {
                char *q = line; int col_i = 0;
                for (char *tok = strtok(q, "\t\r\n"); tok; tok = strtok(NULL, "\t\r\n"), col_i++)
                    if (col_i >= 9) fprintf(samples_out, "%s\n", tok);
                fclose(samples_out); samples_out = (FILE *)1;
            }
            continue;
        }
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) line[--len] = 0;
        if (len == 0) continue;
        // The first eight tab-separated columns.
        char *col[8];
        int c = 0;
        char *p = line;
        col[c++] = p;
        while (c < 8 && (p = strchr(p, '\t'))) { *p++ = 0; col[c++] = p; }
        if (c < 8) { fprintf(stderr, "vcf2tsv: line %llu has %d columns, a VCF has at least 8\n", lineno, c); return 3; }
        char *t = strchr(col[7], '\t');
        if (t) *t++ = 0;  // FORMAT and the sample columns, if any, follow INFO
        for (int i = 0; i < 7; i++) { put_escaped(col[i], strlen(col[i])); putchar_unlocked('\t'); }

        memset(val, 0, nfields * sizeof(char *));
        memset(isflag, 0, nfields);
        int unknown = 0;
        char *info = col[7];
        if (!(info[0] == '.' && info[1] == 0)) {
            char *s = info;
            while (*s) {
                char *e = strchr(s, ';');
                size_t n = e ? (size_t)(e - s) : strlen(s);
                char *eq = memchr(s, '=', n);
                size_t kn = eq ? (size_t)(eq - s) : n;
                int k = lookup(s, kn);
                if (k >= 0) {
                    if (eq) { val[k] = eq + 1; vlen[k] = n - kn - 1; }
                    else isflag[k] = 1;
                } else if (kn > 0) unknown = 1;
                if (!e) break;
                s = e + 1;
            }
        }
        if (unknown) with_unknown++;
        for (int i = 0; i < nfields; i++) {
            if (val[i]) put_escaped(val[i], vlen[i]);
            else if (isflag[i]) putchar_unlocked('1');
            if (i + 1 < nfields) putchar_unlocked('\t');
        }
        if (argc == 3) {
            if (!t || strncmp(t, "GT", 2) != 0) { fprintf(stderr, "vcf2tsv: line %llu has no leading GT in FORMAT\n", lineno); return 3; }
            char *smp = strchr(t, '\t');
            gtn[0] = gtn[1] = gtn[2] = 0;
            unsigned idx_s = 0;
            while (smp) {
                smp++;
                // GT is the sample field up to ':' or tab: a|b, a/b, or a single allele (haploid).
                char *a = smp, *sep = NULL, *end = smp;
                while (*end && *end != '\t' && *end != ':') { if (*end == '|' || *end == '/') sep = end; end++; }
                char buf[24]; int nb = snprintf(buf, sizeof buf, "%u,", idx_s);
                int missing = (*a == '.') || (sep && sep[1] == '.');
                int alt1 = !missing && *a != '0';
                int alt2 = !missing && sep && sep[1] != '0';
                int which[3] = {alt1, alt2, missing};
                for (int w = 0; w < 3; w++) if (which[w]) {
                    if (gtn[w] + nb + 1 > gtcap[w]) { gtcap[w] = (gtn[w] + nb + 1) * 2; gtbuf[w] = realloc(gtbuf[w], gtcap[w]); }
                    memcpy(gtbuf[w] + gtn[w], buf, nb); gtn[w] += nb;
                }
                idx_s++;
                smp = strchr(end, '\t');
            }
            for (int w = 0; w < 3; w++) {
                putchar_unlocked('\t');
                if (gtn[w]) fwrite_unlocked(gtbuf[w], 1, gtn[w] - 1, stdout);   // without the last comma
            }
        }
        putchar_unlocked('\n');
        records++;
    }
    free(line);
    if (fflush(stdout) != 0 || ferror(stdout)) { perror("vcf2tsv: write"); return 1; }
    if (ferror(stdin)) { perror("vcf2tsv: read"); return 1; }
    fprintf(stderr, "vcf2tsv: %llu records, %llu with fields not in the list\n", records, with_unknown);
    return 0;
}

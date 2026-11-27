// fasta2tsv - FASTA on stdin to TabSeparated on stdout, one record per line:
//
//     <id> TAB <description> TAB <sequence> NEWLINE
//
// id is the header up to the first space or tab, description the rest of it (may be empty), and
// the sequence is every following line concatenated, with line breaks and carriage returns
// removed. Nothing else is changed: case, gaps, IUPAC codes and '*' stop symbols are kept as the
// source wrote them.
//
// Why C: the sequence corpora here run to terabytes uncompressed (GenBank, RefSeq, nr/nt, NCBI
// Virus's 279 GiB), and mawk managed 18 MB/s on this machine - four hours for NCBI Virus alone,
// longer than zstd takes to decode it. This keeps up with the decompressor.
//
// TabSeparated escaping is applied to the id and description (backslash, tab, and the newline
// that cannot occur but is cheap to handle). Sequences never contain either, so they are copied
// raw; a tab or backslash inside sequence data is treated as an error, since it means the input
// is not FASTA.
//
// Build: cc -O2 -o fasta2tsv fasta2tsv.c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char inbuf[1 << 22], outbuf[1 << 22];

static void put_escaped(const char *s, size_t n) {
    for (size_t i = 0; i < n; i++) {
        char c = s[i];
        if (c == '\\') fputs("\\\\", stdout);
        else if (c == '\t') fputs("\\t", stdout);
        else if (c == '\n') fputs("\\n", stdout);
        else putchar_unlocked(c);
    }
}

int main(void) {
    setvbuf(stdin, inbuf, _IOFBF, sizeof inbuf);
    setvbuf(stdout, outbuf, _IOFBF, sizeof outbuf);
    char *line = NULL;
    size_t cap = 0;
    ssize_t len;
    int open = 0;
    unsigned long long records = 0, lineno = 0;
    while ((len = getline(&line, &cap, stdin)) != -1) {
        lineno++;
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) len--;
        if (len > 0 && line[0] == '>') {
            if (open) putchar_unlocked('\n');
            const char *h = line + 1;
            size_t hn = (size_t)len - 1, i = 0;
            while (i < hn && h[i] != ' ' && h[i] != '\t') i++;
            put_escaped(h, i);
            putchar_unlocked('\t');
            size_t j = i;
            while (j < hn && (h[j] == ' ' || h[j] == '\t')) j++;
            put_escaped(h + j, hn - j);
            putchar_unlocked('\t');
            open = 1;
            records++;
        } else if (len > 0) {
            if (!open) {
                fprintf(stderr, "fasta2tsv: sequence before the first header at line %llu\n", lineno);
                return 2;
            }
            if (memchr(line, '\t', len) || memchr(line, '\\', len)) {
                fprintf(stderr, "fasta2tsv: tab or backslash in sequence data at line %llu\n", lineno);
                return 2;
            }
            fwrite_unlocked(line, 1, len, stdout);
        }
    }
    if (open) putchar_unlocked('\n');
    free(line);
    if (fflush(stdout) != 0 || ferror(stdout)) { perror("fasta2tsv: write"); return 1; }
    if (ferror(stdin)) { perror("fasta2tsv: read"); return 1; }
    fprintf(stderr, "fasta2tsv: %llu records\n", records);
    return 0;
}

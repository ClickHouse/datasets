/* Turn one Asagi/FoolFuuka CSV dump into something ClickHouse can read.
 *
 * 4plebs publishes its archive as MySQL `SELECT ... INTO OUTFILE` output: fields terminated
 * by `,`, optionally enclosed by `"`, escaped by `\`, lines terminated by `\n`, and NULL
 * written as a bare `\N`. No CSV reader will take it. ClickHouse's CSV expects `""` for an
 * embedded quote and treats a backslash as an ordinary character, so a comment containing a
 * `"` - which MySQL wrote as `\"` - ends the field early and shifts every column after it.
 *
 * But MySQL's escaping is ClickHouse's TabSeparated escaping. `\n`, `\r`, `\\` and `\N` mean
 * exactly the same thing in both, and `\"` reads back as `"` because TSV returns the character
 * itself for an escape it does not recognise. The only differences are the delimiter and the
 * enclosing quotes, and since every literal quote inside a field is escaped, an *unescaped*
 * quote is unambiguously an enclosure. So the whole conversion is:
 *
 *   - drop unescaped `"`                      (an enclosure, not data)
 *   - unescaped `,` outside quotes -> tab     (the field delimiter)
 *   - a raw tab anywhere -> `\t`              (or it would become a delimiter)
 *   - everything else, including every backslash escape, passes through untouched
 *
 * A `\` followed by a real newline - which is how MySQL writes a line break inside a field -
 * survives as `\` + newline, and TSV reads that as a newline within the field rather than as
 * the end of the row, which is what it means.
 *
 *   cc -O2 -o asagi2tsv asagi2tsv.c
 *   zcat board.csv.gz | ./asagi2tsv > board.tsv
 */
#include <stdio.h>
#include <string.h>

#define BUF (1 << 22)

int main(void) {
    static unsigned char in[BUF], out[2 * BUF + 8];
    size_t n, o;
    int inq = 0, esc = 0;

    while ((n = fread(in, 1, BUF, stdin)) > 0) {
        o = 0;
        for (size_t i = 0; i < n; i++) {
            unsigned char c = in[i];
            if (esc) {                       /* the byte after a backslash is data, whatever it is */
                out[o++] = (c == '\t') ? 't' : c;
                esc = 0;
            } else if (c == '\\') {
                out[o++] = c;
                esc = 1;
            } else if (c == '"') {
                inq = !inq;                  /* an enclosure; emit nothing */
            } else if (c == ',' && !inq) {
                out[o++] = '\t';
            } else if (c == '\t') {
                out[o++] = '\\';
                out[o++] = 't';
            } else {
                out[o++] = c;
            }
        }
        if (fwrite(out, 1, o, stdout) != o) { perror("write"); return 1; }
    }
    if (ferror(stdin)) { perror("read"); return 1; }
    return 0;
}

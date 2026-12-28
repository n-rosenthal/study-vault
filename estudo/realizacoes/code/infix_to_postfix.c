/* infix_to_postfix.c — syntax-directed translator (infix -> postfix)
 *
 * Build:  cc -std=c11 -Wall -Wextra -O2 -o infix_to_postfix infix_to_postfix.c
 * Usage:  ./infix_to_postfix "(a + b) * c"
 */
#include <ctype.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---------------- tokens ---------------- */

typedef enum {
    TK_EOF = 0, TK_IDENT, TK_NUMBER,
    TK_PLUS, TK_MINUS, TK_STAR, TK_SLASH,
    TK_LPAREN, TK_RPAREN
} TokenKind;

typedef struct {
    TokenKind kind;
    const char *start;
    size_t len;
    size_t pos;          /* byte offset into input */
} Token;

/* ---------------- output buffer ---------------- */

typedef struct {
    char *data;
    size_t len, cap;
} Buf;

static int buf_init(Buf *b) {
    b->cap = 64;
    b->len = 0;
    b->data = malloc(b->cap);
    return b->data != NULL;
}

static int buf_reserve(Buf *b, size_t extra) {
    if (b->len + extra <= b->cap) return 1;
    size_t ncap = b->cap ? b->cap : 64;
    while (ncap < b->len + extra) ncap *= 2;
    char *nd = realloc(b->data, ncap);
    if (!nd) return 0;
    b->data = nd;
    b->cap  = ncap;
    return 1;
}

static int buf_push(Buf *b, const char *s, size_t n) {
    if (!buf_reserve(b, n)) return 0;
    memcpy(b->data + b->len, s, n);
    b->len += n;
    return 1;
}

/* Append a token with a single space separator between tokens. */
static int buf_append_tok(Buf *b, const char *s, size_t n) {
    if (b->len > 0 && !buf_push(b, " ", 1)) return 0;
    return buf_push(b, s, n);
}

static void buf_free(Buf *b) {
    free(b->data);
    b->data = NULL;
    b->len = b->cap = 0;
}

/* ---------------- lexer ---------------- */

static int tokenize(const char *input, Token **out_toks, size_t *out_n,
                    char *err, size_t errsz) {
    size_t cap = 16, n = 0;
    Token *toks = malloc(cap * sizeof *toks);
    if (!toks) { snprintf(err, errsz, "out of memory"); return 0; }

    const char *p = input;
    while (*p) {
        if (isspace((unsigned char)*p)) { p++; continue; }

        if (n + 2 > cap) {
            cap *= 2;
            Token *nt = realloc(toks, cap * sizeof *toks);
            if (!nt) { free(toks); snprintf(err, errsz, "out of memory"); return 0; }
            toks = nt;
        }

        Token t = { .start = p, .pos = (size_t)(p - input) };
        unsigned char c = (unsigned char)*p;

        if (isalpha(c) || c == '_') {
            t.kind = TK_IDENT;
            p++;
            while (isalnum((unsigned char)*p) || *p == '_') p++;
        } else if (isdigit(c)) {
            t.kind = TK_NUMBER;
            p++;
            while (isdigit((unsigned char)*p)) p++;
            /* reject "123abc" style mixups */
            if (isalpha((unsigned char)*p) || *p == '_') {
                snprintf(err, errsz,
                         "invalid identifier starting at position %zu", t.pos);
                free(toks);
                return 0;
            }
        } else if (c == '+') { t.kind = TK_PLUS;   p++; }
        else if (c == '-')   { t.kind = TK_MINUS;  p++; }
        else if (c == '*')   { t.kind = TK_STAR;   p++; }
        else if (c == '/')   { t.kind = TK_SLASH;  p++; }
        else if (c == '(')   { t.kind = TK_LPAREN; p++; }
        else if (c == ')')   { t.kind = TK_RPAREN; p++; }
        else {
            snprintf(err, errsz,
                     "unexpected character '%c' at position %zu", c, t.pos);
            free(toks);
            return 0;
        }

        t.len = (size_t)(p - t.start);
        toks[n++] = t;
    }

    /* EOF sentinel */
    if (n + 1 > cap) {
        Token *nt = realloc(toks, (cap + 1) * sizeof *toks);
        if (!nt) { free(toks); snprintf(err, errsz, "out of memory"); return 0; }
        toks = nt;
    }
    toks[n++] = (Token){ .kind = TK_EOF, .start = p, .len = 0,
                         .pos = (size_t)(p - input) };

    *out_toks = toks;
    *out_n    = n;
    return 1;
}

/* ---------------- parser (syntax-directed) ---------------- */

typedef struct {
    const Token *toks;
    size_t n, pos;
    Buf *out;
    int depth, max_depth;
    char *err;
    size_t errsz;
} Parser;

static const Token *peek(Parser *P) { return &P->toks[P->pos]; }

static const Token *take(Parser *P) {
    const Token *t = &P->toks[P->pos];
    if (P->pos < P->n) P->pos++;
    return t;
}

static int set_err(Parser *P, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(P->err, P->errsz, fmt, ap);
    va_end(ap);
    return 0;
}

static int parse_E(Parser *P);   /* forward */

/* F -> ( E ) | ident | number */
static int parse_F(Parser *P) {
    const Token *t = peek(P);
    if (t->kind == TK_LPAREN) {
        take(P);
        if (!parse_E(P)) return 0;
        if (peek(P)->kind != TK_RPAREN)
            return set_err(P, "expected ')' at position %zu", peek(P)->pos);
        take(P);
        return 1;
    }
    if (t->kind == TK_IDENT || t->kind == TK_NUMBER) {
        if (!buf_append_tok(P->out, t->start, t->len))
            return set_err(P, "out of memory");
        take(P);
        return 1;
    }
    return set_err(P, "expected operand at position %zu", t->pos);
}

/* T -> F { (*|/) F emit(op) }  (iterative form of T′ rule) */
static int parse_T(Parser *P) {
    if (!parse_F(P)) return 0;
    for (;;) {
        const Token *t = peek(P);
        if (t->kind != TK_STAR && t->kind != TK_SLASH) break;
        char op = t->start[0];
        take(P);
        if (!parse_F(P)) return 0;
        char s[2] = { op, 0 };
        if (!buf_append_tok(P->out, s, 1))
            return set_err(P, "out of memory");
    }
    return 1;
}

/* E -> T { (+|-) T emit(op) }  (iterative form of E′ rule) */
static int parse_E(Parser *P) {
    if (++P->depth > P->max_depth)
        return set_err(P, "maximum nesting depth exceeded");

    int ok = parse_T(P);
    if (ok) {
        for (;;) {
            const Token *t = peek(P);
            if (t->kind != TK_PLUS && t->kind != TK_MINUS) break;
            char op = t->start[0];
            take(P);
            if (!parse_T(P)) { ok = 0; break; }
            char s[2] = { op, 0 };
            if (!buf_append_tok(P->out, s, 1)) {
                ok = set_err(P, "out of memory");
                break;
            }
        }
    }
    P->depth--;
    return ok;
}

/* ---------------- public entry point ---------------- */

int infix_to_postfix(const char *input, char **output,
                     char *err, size_t errsz) {
    Token *toks = NULL;
    size_t ntoks = 0;
    if (!tokenize(input, &toks, &ntoks, err, errsz)) return 0;

    Buf out;
    if (!buf_init(&out)) {
        free(toks);
        snprintf(err, errsz, "out of memory");
        return 0;
    }

    Parser P = {
        .toks      = toks,
        .n         = ntoks,
        .pos       = 0,
        .out       = &out,
        .depth     = 0,
        .max_depth = 500,
        .err       = err,
        .errsz     = errsz,
    };

    int ok = parse_E(&P);
    if (ok && peek(&P)->kind != TK_EOF)
        ok = set_err(&P, "unexpected trailing input at position %zu",
                     peek(&P)->pos);

    free(toks);

    if (!ok) { buf_free(&out); return 0; }

    if (!buf_reserve(&out, 1)) {          /* room for NUL */
        buf_free(&out);
        snprintf(err, errsz, "out of memory");
        return 0;
    }
    out.data[out.len] = '\0';
    *output = out.data;
    return 1;
}

/* ---------------- driver ---------------- */

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s \"<expression>\"\n", argv[0]);
        return 1;
    }
    char *out = NULL;
    char err[256];
    if (!infix_to_postfix(argv[1], &out, err, sizeof err)) {
        fprintf(stderr, "error: %s\n", err);
        return 1;
    }
    printf("%s\n", out);
    free(out);
    return 0;
}

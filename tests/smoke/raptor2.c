/* zig-raptor2 smoke test: parses Turtle and RDF/XML (libxml2) documents
   held in memory, serializes the Turtle triples as N-Triples and compares
   the lines, parses two documents with one Turtle parser and checks
   that the second one's @prefix does not stay defined for a third one
   (patch 0008), resolves a relative URI, checks that the parsers and serializers the
   package promises are registered (GRDDL needs libxslt) and that the WWW
   layer is libcurl (raptor_www_get_connection gives the CURL handle;
   nothing is fetched); prints OK. Offline. */
#include <stdio.h>
#include <string.h>
#include <raptor2.h>

static const char ttl[] =
    "@prefix ex: <http://example.org/> .\n"
    "ex:a ex:p \"x\" , \"y\" ;\n"
    "     ex:q ex:b .\n";

static const char rdfxml[] =
    "<?xml version='1.0'?>\n"
    "<rdf:RDF xmlns:rdf='http://www.w3.org/1999/02/22-rdf-syntax-ns#'"
    " xmlns:ex='http://example.org/'>"
    "<rdf:Description rdf:about='http://example.org/c'>"
    "<ex:p>z</ex:p><ex:q rdf:resource='http://example.org/d'/>"
    "</rdf:Description></rdf:RDF>";

static const char *const want[] = {
    "<http://example.org/a> <http://example.org/p> \"x\" .",
    "<http://example.org/a> <http://example.org/p> \"y\" .",
    "<http://example.org/a> <http://example.org/q> <http://example.org/b> .",
};

struct ctx {
    int count;
    raptor_serializer *ser;
};

static void on_statement(void *user_data, raptor_statement *st) {
    struct ctx *c = (struct ctx *)user_data;
    c->count++;
    if (c->ser) raptor_serializer_serialize_statement(c->ser, st);
}

/* error messages, counted: the undeclared prefix check expects one */
static int log_errors;

static void on_log(void *user_data, raptor_log_message *m) {
    (void)user_data;
    if (m->level >= RAPTOR_LOG_LEVEL_ERROR) log_errors++;
    printf("raptor log (level %d): %s\n", (int)m->level, m->text ? m->text : "");
}

/* the number of statements, -1 on a parse error */
static int parse(raptor_world *w, const char *syntax, const char *data, raptor_serializer *ser) {
    raptor_parser *p = raptor_new_parser(w, syntax);
    if (!p) {
        printf("FAIL: no %s parser\n", syntax);
        return -1;
    }
    raptor_uri *base = raptor_new_uri(w, (const unsigned char *)"http://example.org/");
    struct ctx c = {0, ser};
    raptor_parser_set_statement_handler(p, &c, on_statement);
    int rc = raptor_parser_parse_start(p, base);
    if (!rc) rc = raptor_parser_parse_chunk(p, (const unsigned char *)data, strlen(data), 1);
    raptor_free_uri(base);
    raptor_free_parser(p);
    return rc ? -1 : c.count;
}

int main(void) {
    int bad = 0;
    printf("raptor %s\n", raptor_version_string);
    raptor_world *w = raptor_new_world();
    if (w) raptor_world_set_log_handler(w, NULL, on_log);
    if (!w || raptor_world_open(w)) {
        printf("FAIL: raptor_world_open\n");
        return 1;
    }

    /* Turtle, serialized as N-Triples */
    raptor_serializer *ser = raptor_new_serializer(w, "ntriples");
    void *out = NULL;
    size_t len = 0;
    if (!ser || raptor_serializer_start_to_string(ser, NULL, &out, &len)) {
        printf("FAIL: ntriples serializer\n");
        return 1;
    }
    int n = parse(w, "turtle", ttl, ser);
    raptor_serializer_serialize_end(ser);
    raptor_free_serializer(ser);
    if (n != 3) {
        printf("FAIL: turtle gave %d statements, want 3\n", n);
        bad++;
    }
    for (size_t i = 0; i < sizeof want / sizeof want[0]; i++) {
        if (!out || !strstr((const char *)out, want[i])) {
            printf("FAIL: no line %s in\n%s\n", want[i], out ? (const char *)out : "(null)");
            bad++;
        }
    }
    if (out) printf("ntriples:\n%s", (const char *)out);
    raptor_free_memory(out);

    /* one Turtle parser, two documents (patch 0008) */
    raptor_parser *tp = raptor_new_parser(w, "turtle");
    raptor_uri *tbase = raptor_new_uri(w, (const unsigned char *)"http://example.org/");
    for (int k = 0; tp && k < 2; k++) {
        struct ctx c = {0, NULL};
        raptor_parser_set_statement_handler(tp, &c, on_statement);
        int rc = raptor_parser_parse_start(tp, tbase);
        if (!rc) rc = raptor_parser_parse_chunk(tp, (const unsigned char *)ttl, strlen(ttl), 1);
        if (rc || c.count != 3) {
            printf("FAIL: turtle document %d with one parser: rc %d, %d statements, want 3\n", k + 1, rc, c.count);
            bad++;
        }
    }
    /* the same parser, a third document without @prefix: ex: is not
       declared in it (the lexer stops at the first ex: name, so no
       statement and one error) */
    static const char noprefix[] = "ex:a ex:p \"x\" .\n";
    if (tp) {
        struct ctx c = {0, NULL};
        raptor_parser_set_statement_handler(tp, &c, on_statement);
        int before = log_errors;
        int rc = raptor_parser_parse_start(tp, tbase);
        if (!rc) rc = raptor_parser_parse_chunk(tp, (const unsigned char *)noprefix, strlen(noprefix), 1);
        if (c.count != 0 || log_errors == before) {
            printf("FAIL: a prefix of the previous document stayed defined: rc %d, %d statements, %d errors\n", rc, c.count, log_errors - before);
            bad++;
        }
    }
    if (tp) raptor_free_parser(tp);
    raptor_free_uri(tbase);

    /* RDF/XML through libxml2 */
    n = parse(w, "rdfxml", rdfxml, NULL);
    if (n != 2) {
        printf("FAIL: rdfxml gave %d statements, want 2\n", n);
        bad++;
    } else {
        printf("rdfxml: %d statements\n", n);
    }

    /* relative URI resolution (raptor_uri_normalize_path) */
    raptor_uri *base = raptor_new_uri(w, (const unsigned char *)"http://example.org/a/b");
    raptor_uri *rel = raptor_new_uri_relative_to_base(w, base, (const unsigned char *)"../c");
    const char *rs = rel ? (const char *)raptor_uri_as_string(rel) : "(null)";
    if (strcmp(rs, "http://example.org/c") != 0) {
        printf("FAIL: ../c against http://example.org/a/b gave %s\n", rs);
        bad++;
    }
    if (rel) raptor_free_uri(rel);
    raptor_free_uri(base);

    /* the parsers and serializers of this build */
    const char *parsers[] = {"rdfxml", "ntriples", "turtle", "trig", "nquads", "rdfa", "rss-tag-soup", "grddl", "guess"};
    for (size_t i = 0; i < sizeof parsers / sizeof parsers[0]; i++) {
        if (!raptor_world_is_parser_name(w, parsers[i])) {
            printf("FAIL: no parser %s\n", parsers[i]);
            bad++;
        }
    }
    const char *sers[] = {"rdfxml", "rdfxml-abbrev", "turtle", "ntriples", "nquads", "json", "dot", "html", "atom", "rss-1.0"};
    for (size_t i = 0; i < sizeof sers / sizeof sers[0]; i++) {
        if (!raptor_world_is_serializer_name(w, sers[i])) {
            printf("FAIL: no serializer %s\n", sers[i]);
            bad++;
        }
    }

    /* the WWW layer: libcurl's handle */
    raptor_www *www = raptor_new_www(w);
    if (!www || !raptor_www_get_connection(www)) {
        printf("FAIL: no libcurl WWW connection\n");
        bad++;
    }
    if (www) raptor_free_www(www);

    raptor_free_world(w);
    if (bad) return 1;
    printf("OK\n");
    return 0;
}

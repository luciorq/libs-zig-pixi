/* zig-redland smoke test: the in-memory hashes store the CRAN package
   redland uses (hash-type 'memory'), a Turtle document parsed into a
   model and, with the same parser, into a second model, a SPARQL query
   through librdf's Rasqal query engine, the model serialized as
   N-Triples, a statement added to and counted in the built-in SQLite
   store (a new file in the working directory, removed afterwards), and
   librdf's MD5 digest of "abc"; prints OK. Offline. */
#include <stdio.h>
#include <string.h>
#include <redland.h>

static const char ttl[] =
    "@prefix ex: <http://example.org/> .\n"
    "ex:a ex:name \"Alice\" ; ex:knows ex:b .\n"
    "ex:b ex:name \"Bob\" ; ex:knows ex:a .\n";

static const char query[] =
    "PREFIX ex: <http://example.org/>\n"
    "SELECT ?n WHERE { ?x ex:knows ex:a ; ex:name ?n }\n";

static const char line[] = "<http://example.org/a> <http://example.org/name> \"Alice\" .";

int main(void) {
    int bad = 0;
    printf("redland %s\n", librdf_version_string);
    librdf_world *w = librdf_new_world();
    if (!w) {
        printf("FAIL: librdf_new_world\n");
        return 1;
    }
    librdf_world_open(w);
    librdf_uri *base = librdf_new_uri(w, (const unsigned char *)"http://example.org/");

    /* hashes/memory store, Turtle parser */
    librdf_storage *st = librdf_new_storage(w, "hashes", "smoke", "hash-type='memory'");
    librdf_model *m = st ? librdf_new_model(w, st, NULL) : NULL;
    librdf_parser *p = librdf_new_parser(w, "turtle", NULL, NULL);
    if (!m || !p || librdf_parser_parse_string_into_model(p, (const unsigned char *)ttl, base, m)) {
        printf("FAIL: hashes store, model or turtle parse\n");
        return 1;
    }
    int size = librdf_model_size(m);
    printf("model size %d\n", size);
    if (size != 4) {
        printf("FAIL: model size %d, want 4\n", size);
        bad++;
    }

    /* the same parser, a second document (zig-raptor2 patch 0008) */
    librdf_storage *st2 = librdf_new_storage(w, "hashes", "smoke2", "hash-type='memory'");
    librdf_model *m2 = st2 ? librdf_new_model(w, st2, NULL) : NULL;
    if (!m2 || librdf_parser_parse_string_into_model(p, (const unsigned char *)ttl, base, m2) || librdf_model_size(m2) != 4) {
        printf("FAIL: second turtle document with the same parser\n");
        bad++;
    }
    if (m2) librdf_free_model(m2);
    if (st2) librdf_free_storage(st2);

    /* SPARQL through Rasqal */
    librdf_query *q = librdf_new_query(w, "sparql", NULL, (const unsigned char *)query, base);
    librdf_query_results *r = q ? librdf_model_query_execute(m, q) : NULL;
    int rows = 0;
    if (!r) {
        printf("FAIL: sparql query\n");
        bad++;
    } else {
        while (!librdf_query_results_finished(r)) {
            librdf_node *n = librdf_query_results_get_binding_value_by_name(r, "n");
            const char *v = n ? (const char *)librdf_node_get_literal_value(n) : "(unbound)";
            printf("row %d: n=%s\n", rows, v);
            if (strcmp(v, "Bob") != 0) {
                printf("FAIL: n=%s, want Bob\n", v);
                bad++;
            }
            if (n) librdf_free_node(n);
            rows++;
            librdf_query_results_next(r);
        }
        librdf_free_query_results(r);
    }
    if (rows != 1) {
        printf("FAIL: %d rows, want 1\n", rows);
        bad++;
    }
    if (q) librdf_free_query(q);

    /* N-Triples serializer */
    librdf_serializer *s = librdf_new_serializer(w, "ntriples", NULL, NULL);
    unsigned char *out = s ? librdf_serializer_serialize_model_to_string(s, base, m) : NULL;
    if (!out || !strstr((const char *)out, line)) {
        printf("FAIL: no line %s in\n%s\n", line, out ? (const char *)out : "(null)");
        bad++;
    }
    if (out) librdf_free_memory(out);
    if (s) librdf_free_serializer(s);

    /* SQLite store (built in, no module loading) */
    const char *db = "redland-smoke.db";
    remove(db);
    librdf_storage *sq = librdf_new_storage(w, "sqlite", db, "new='yes'");
    librdf_model *sm = sq ? librdf_new_model(w, sq, NULL) : NULL;
    if (!sm) {
        printf("FAIL: sqlite store\n");
        bad++;
    } else {
        librdf_node *subj = librdf_new_node_from_uri_string(w, (const unsigned char *)"http://example.org/a");
        librdf_node *pred = librdf_new_node_from_uri_string(w, (const unsigned char *)"http://example.org/name");
        librdf_node *obj = librdf_new_node_from_literal(w, (const unsigned char *)"Alice", NULL, 0);
        if (librdf_model_add(sm, subj, pred, obj)) {
            printf("FAIL: sqlite add\n");
            bad++;
        }
        int sqsize = librdf_model_size(sm);
        printf("sqlite model size %d\n", sqsize);
        if (sqsize != 1) {
            printf("FAIL: sqlite model size %d, want 1\n", sqsize);
            bad++;
        }
        librdf_free_model(sm);
    }
    if (sq) librdf_free_storage(sq);
    remove(db);

    /* MD5 digest */
    librdf_digest *d = librdf_new_digest(w, "MD5");
    char *hex = NULL;
    if (d) {
        librdf_digest_init(d);
        librdf_digest_update_string(d, (const unsigned char *)"abc");
        librdf_digest_final(d);
        hex = librdf_digest_to_string(d);
    }
    if (!hex || strcmp(hex, "900150983cd24fb0d6963f7d28e17f72") != 0) {
        printf("FAIL: MD5(abc) = %s\n", hex ? hex : "(null)");
        bad++;
    }
    if (hex) librdf_free_memory(hex);
    if (d) librdf_free_digest(d);

    librdf_free_parser(p);
    librdf_free_model(m);
    librdf_free_storage(st);
    librdf_free_uri(base);
    librdf_free_world(w);
    if (bad) return 1;
    printf("OK\n");
    return 0;
}

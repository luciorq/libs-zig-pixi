/* zig-rasqal smoke test: a SPARQL query over a Turtle graph held in
   memory (read by raptor), with a case-insensitive REGEX filter (the
   POSIX regex library), xsd:decimal addition (GMP decimals: 0.1 + 0.2
   is exactly 0.3) and ORDER BY; the rows are compared with the expected
   ones; prints OK. Offline. */
#include <stdio.h>
#include <string.h>
#include <rasqal.h>

static const char data[] =
    "@prefix ex: <http://example.org/> .\n"
    "ex:a ex:name \"Alice\" ; ex:v 0.1 .\n"
    "ex:b ex:name \"bob\" ; ex:v 0.2 .\n"
    "ex:c ex:name \"Carol\" ; ex:v 0.3 .\n";

static const char query[] =
    "PREFIX ex: <http://example.org/>\n"
    "SELECT ?n ?s WHERE {\n"
    "  ex:a ex:v ?v1 . ?x ex:name ?n ; ex:v ?v2 .\n"
    "  FILTER(REGEX(?n, \"^[ab]\", \"i\"))\n"
    "  BIND(?v1 + ?v2 AS ?s)\n"
    "} ORDER BY ?n\n";

static const char *const want[][2] = {{"Alice", "0.2"}, {"bob", "0.3"}};

static const char *str(rasqal_literal *l) {
    const unsigned char *s = l ? rasqal_literal_as_string(l) : NULL;
    return s ? (const char *)s : "(unbound)";
}

int main(void) {
    int bad = 0;
    printf("rasqal %s\n", rasqal_version_string);
    rasqal_world *w = rasqal_new_world();
    if (!w || rasqal_world_open(w)) {
        printf("FAIL: rasqal_world_open\n");
        return 1;
    }
    raptor_world *rw = rasqal_world_get_raptor(w);
    raptor_uri *base = raptor_new_uri(rw, (const unsigned char *)"http://example.org/");
    raptor_iostream *io = raptor_new_iostream_from_string(rw, (void *)data, strlen(data));
    rasqal_data_graph *dg = rasqal_new_data_graph_from_iostream(w, io, base, NULL, RASQAL_DATA_GRAPH_BACKGROUND, NULL, "turtle", NULL);
    rasqal_query *q = rasqal_new_query(w, "sparql", NULL);
    if (!io || !dg || !q) {
        printf("FAIL: query setup\n");
        return 1;
    }
    if (rasqal_query_prepare(q, (const unsigned char *)query, base)) {
        printf("FAIL: rasqal_query_prepare\n");
        return 1;
    }
    /* after prepare, as roqet does: preparing a SELECT query resets its
       data graphs to the query's own FROM clauses
       (rasqal_query_reset_select_query) */
    if (rasqal_query_add_data_graph(q, dg)) {
        printf("FAIL: rasqal_query_add_data_graph\n");
        return 1;
    }
    rasqal_query_results *r = rasqal_query_execute(q);
    if (!r) {
        printf("FAIL: rasqal_query_execute\n");
        return 1;
    }
    size_t row = 0;
    while (!rasqal_query_results_finished(r)) {
        const char *n = str(rasqal_query_results_get_binding_value_by_name(r, (const unsigned char *)"n"));
        const char *s = str(rasqal_query_results_get_binding_value_by_name(r, (const unsigned char *)"s"));
        printf("row %zu: n=%s s=%s\n", row, n, s);
        if (row >= sizeof want / sizeof want[0]) {
            printf("FAIL: extra row\n");
            bad++;
        } else if (strcmp(n, want[row][0]) != 0 || strcmp(s, want[row][1]) != 0) {
            printf("FAIL: row %zu, want n=%s s=%s\n", row, want[row][0], want[row][1]);
            bad++;
        }
        row++;
        rasqal_query_results_next(r);
    }
    if (row != sizeof want / sizeof want[0]) {
        printf("FAIL: %zu rows, want %zu\n", row, sizeof want / sizeof want[0]);
        bad++;
    }
    rasqal_free_query_results(r);
    rasqal_free_query(q);
    raptor_free_iostream(io);
    raptor_free_uri(base);
    rasqal_free_world(w);
    if (bad) return 1;
    printf("OK\n");
    return 0;
}

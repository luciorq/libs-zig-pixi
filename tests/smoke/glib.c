/* zig-glib smoke test: GLib (a GHashTable, g_strdup_printf, UTF-8
 * validation and case folding, a GRegex through PCRE2), GObject (a new
 * type with a property and a signal, its marshaller called through
 * libffi's generic closure), GModule (supported or not) and GIO (a
 * GMemoryInputStream read through a GDataInputStream, a GZlibCompressor
 * round trip through zlib); prints OK. */
#include <stdio.h>
#include <string.h>
#include <glib.h>
#include <glib-object.h>
#include <gmodule.h>
#include <gio/gio.h>

static int failures = 0;

#define CHECK(cond, what)                                                  \
    do {                                                                   \
        if (!(cond)) {                                                     \
            fprintf(stderr, "glib smoke: FAIL %s\n", what);                \
            failures++;                                                    \
        }                                                                  \
    } while (0)

/* A GObject type with an int property and a signal with an argument. */
#define SMOKE_TYPE_COUNTER (smoke_counter_get_type())
G_DECLARE_FINAL_TYPE(SmokeCounter, smoke_counter, SMOKE, COUNTER, GObject)

struct _SmokeCounter {
    GObject parent_instance;
    int value;
};

G_DEFINE_TYPE(SmokeCounter, smoke_counter, G_TYPE_OBJECT)

enum { PROP_0, PROP_VALUE, N_PROPS };
static GParamSpec *props[N_PROPS];
static guint signal_bumped;

static void smoke_counter_set_property(GObject *obj, guint id, const GValue *v, GParamSpec *p) {
    SmokeCounter *self = SMOKE_COUNTER(obj);
    if (id == PROP_VALUE) self->value = g_value_get_int(v);
    else G_OBJECT_WARN_INVALID_PROPERTY_ID(obj, id, p);
}

static void smoke_counter_get_property(GObject *obj, guint id, GValue *v, GParamSpec *p) {
    SmokeCounter *self = SMOKE_COUNTER(obj);
    if (id == PROP_VALUE) g_value_set_int(v, self->value);
    else G_OBJECT_WARN_INVALID_PROPERTY_ID(obj, id, p);
}

static void smoke_counter_class_init(SmokeCounterClass *klass) {
    GObjectClass *oc = G_OBJECT_CLASS(klass);
    oc->set_property = smoke_counter_set_property;
    oc->get_property = smoke_counter_get_property;
    props[PROP_VALUE] = g_param_spec_int("value", NULL, NULL, 0, 1000, 0, G_PARAM_READWRITE);
    g_object_class_install_properties(oc, N_PROPS, props);
    /* no C marshaller: GObject marshals through libffi (g_cclosure_marshal_generic) */
    signal_bumped = g_signal_new("bumped", SMOKE_TYPE_COUNTER, G_SIGNAL_RUN_LAST, 0,
                                 NULL, NULL, NULL, G_TYPE_NONE, 2, G_TYPE_INT, G_TYPE_DOUBLE);
}

static void smoke_counter_init(SmokeCounter *self) { self->value = 1; }

static void on_bumped(SmokeCounter *c, int by, double scale, gpointer data) {
    *(int *)data += (int)(by * scale);
    c->value += by;
}

int main(void) {
    /* GLib: hash table, printf, UTF-8, regex (PCRE2) */
    GHashTable *h = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, NULL);
    for (int i = 0; i < 100; i++)
        g_hash_table_insert(h, g_strdup_printf("key-%03d", i), GINT_TO_POINTER(i * 7));
    CHECK(g_hash_table_size(h) == 100, "hash table size");
    CHECK(GPOINTER_TO_INT(g_hash_table_lookup(h, "key-042")) == 294, "hash table lookup");
    g_hash_table_destroy(h);

    char *s = g_strdup_printf("%s-%d-%.2f", "glib", GLIB_MAJOR_VERSION, 1.5);
    CHECK(strcmp(s, "glib-2-1.50") == 0, "g_strdup_printf");
    g_free(s);

    const char *good = "Gr\xc3\xbc\xc3\x9f" "e \xe2\x82\xac";  /* "Gr\u00fc\u00dfe \u20ac" */
    const char *bad = "abc\xc3\x28";
    CHECK(g_utf8_validate(good, -1, NULL), "valid UTF-8");
    CHECK(!g_utf8_validate(bad, -1, NULL), "invalid UTF-8");
    CHECK(g_utf8_strlen(good, -1) == 7, "g_utf8_strlen");
    char *up = g_utf8_strup(good, -1);
    CHECK(strcmp(up, "GR\xc3\x9c" "SSE \xe2\x82\xac") == 0, "g_utf8_strup");
    g_free(up);
    char *latin1 = g_convert(good, -1, "ISO-8859-15", "UTF-8", NULL, NULL, NULL);
    CHECK(latin1 != NULL && strlen(latin1) == 7 && (unsigned char)latin1[6] == 0xa4, "g_convert to ISO-8859-15");
    g_free(latin1);

    GError *err = NULL;
    GRegex *re = g_regex_new("(\\w+)@(\\w+)\\.org", G_REGEX_DEFAULT, G_REGEX_MATCH_DEFAULT, &err);
    CHECK(re != NULL, "g_regex_new");
    if (re) {
        char *out = g_regex_replace(re, "mail bob@gnome.org now", -1, 0, "\\2:\\1", 0, &err);
        CHECK(out && strcmp(out, "mail gnome:bob now") == 0, "g_regex_replace");
        g_free(out);
        g_regex_unref(re);
    }
    g_clear_error(&err);

    /* GObject: a property and a signal through the generic (libffi) marshaller */
    SmokeCounter *c = g_object_new(SMOKE_TYPE_COUNTER, "value", 10, NULL);
    int seen = 0, value = 0;
    g_signal_connect(c, "bumped", G_CALLBACK(on_bumped), &seen);
    g_signal_emit(c, signal_bumped, 0, 5, 2.0);
    g_object_get(c, "value", &value, NULL);
    CHECK(seen == 10, "signal argument");
    CHECK(value == 15, "property after signal");
    CHECK(g_type_is_a(SMOKE_TYPE_COUNTER, G_TYPE_OBJECT), "type hierarchy");
    CHECK(strcmp(g_type_name(SMOKE_TYPE_COUNTER), "SmokeCounter") == 0, "type name");
    g_object_unref(c);

    /* GModule: linked (the answer depends on the OS) */
    (void)g_module_supported();

    /* GIO: a memory stream read line by line; zlib through GZlibCompressor */
    GInputStream *mem = g_memory_input_stream_new_from_data("one\ntwo\nthree\n", -1, NULL);
    GDataInputStream *din = g_data_input_stream_new(mem);
    int lines = 0;
    char *line;
    while ((line = g_data_input_stream_read_line(din, NULL, NULL, NULL)) != NULL) {
        lines++;
        g_free(line);
    }
    CHECK(lines == 3, "GDataInputStream lines");
    g_object_unref(din);
    g_object_unref(mem);

    GConverter *comp = G_CONVERTER(g_zlib_compressor_new(G_ZLIB_COMPRESSOR_FORMAT_GZIP, 9));
    GConverter *decomp = G_CONVERTER(g_zlib_decompressor_new(G_ZLIB_COMPRESSOR_FORMAT_GZIP));
    char text[512], packed[1024], unpacked[1024];
    for (size_t i = 0; i < sizeof text; i++) text[i] = (char)('a' + i % 7);
    gsize rd = 0, wr = 0, rd2 = 0, wr2 = 0;
    GConverterResult r1 = g_converter_convert(comp, text, sizeof text, packed, sizeof packed,
                                              G_CONVERTER_INPUT_AT_END, &rd, &wr, &err);
    CHECK(r1 == G_CONVERTER_FINISHED && wr > 0 && wr < sizeof text, "gzip compress");
    g_clear_error(&err);
    GConverterResult r2 = g_converter_convert(decomp, packed, wr, unpacked, sizeof unpacked,
                                              G_CONVERTER_INPUT_AT_END, &rd2, &wr2, &err);
    CHECK(r2 == G_CONVERTER_FINISHED && wr2 == sizeof text && memcmp(text, unpacked, sizeof text) == 0,
          "gzip round trip");
    g_clear_error(&err);
    g_object_unref(comp);
    g_object_unref(decomp);

    printf("glib %u.%u.%u\n", glib_major_version, glib_minor_version, glib_micro_version);
    if (failures) return 1;
    printf("OK\n");
    return 0;
}

/* zig-mariadb-connector-c smoke test, with the include style RMariaDB and
   RMySQL use (<mysql.h> through libmariadbclient.pc's
   -I${includedir}/mariadb): the client version, the TLS library the
   connector was built with (OpenSSL), every client plugin built into the
   library (found in the static plugin table, with the plugin directory
   pointed at a directory that does not exist, so no DLL is loaded), SSL
   options on a handle, a connect to 127.0.0.1 port 1 (closed) that must
   fail with a client error (2002 or 2003) within the connect timeout,
   and mysql_real_escape_string. No network; prints OK. The plugins: the
   Windows build also has auth_gssapi_client (SSPI), pvio_npipe and
   pvio_shmem; linux and macOS have no GSSAPI (krb5) and no named pipes
   or shared memory transport. 3.4 (slice12) also has the zlib
   compression plugin; its parsec plugin (plugins/auth/parsec.c,
   GPL-2.0-only) is not built in and must not be found (slice13 D437,
   D439). tests/smoke/mariadb.c is the Windows-only
   predecessor (published Windows packages carry it, slice7 BRIEF). */
#include <stdio.h>
#include <string.h>
#include <time.h>
/* mysql/plugin_auth_common.h (3.2; mysql/plugin_auth.h in 3.4) uses
   Windows types (HANDLE) without including their headers on Windows: a
   client of the plugin API includes them first */
#ifdef _WIN32
#include <winsock2.h>
#include <windows.h>
#endif
#include <mysql.h>
#include <errmsg.h>
#include <mysql/client_plugin.h>

static int ok = 1;

static void fail(const char *what, MYSQL *m) {
    printf("FAIL: %s%s%s\n", what, m ? ": " : "", m ? mysql_error(m) : "");
    ok = 0;
}

int main(void) {
    if (mysql_library_init(0, NULL, NULL) != 0) {
        printf("FAIL: mysql_library_init\n");
        return 1;
    }
    const char *ver = mysql_get_client_info();
    printf("client %s (%s, version id %lu)\n", ver, MARIADB_PACKAGE_VERSION,
           mysql_get_client_version());
    if (strcmp(ver, MARIADB_PACKAGE_VERSION) != 0 || strncmp(ver, "3.", 2) != 0)
        fail("mysql_get_client_info", NULL);

    MYSQL *m = mysql_init(NULL);
    if (m == NULL) {
        printf("FAIL: mysql_init returned NULL\n");
        return 1;
    }

    const char *tls = NULL;
    if (mariadb_get_infov(m, MARIADB_TLS_LIBRARY, &tls) != 0 || tls == NULL)
        fail("MARIADB_TLS_LIBRARY", m);
    else {
        printf("TLS library: %s\n", tls);
        if (strncmp(tls, "OpenSSL 3.", 10) != 0) fail("TLS library is not OpenSSL 3", NULL);
    }

    /* a plugin not in the static table would be loaded as <dir>\<name>.dll
       (<dir>/<name>.so on linux and macOS):
       with a directory that does not exist, that fails instead */
    if (mysql_optionsv(m, MYSQL_PLUGIN_DIR, "zig-libs-no-such-plugin-dir") != 0)
        fail("MYSQL_PLUGIN_DIR", m);
    static const struct { const char *name; int type; } plugins[] = {
        {"mysql_native_password", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"mysql_old_password", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"caching_sha2_password", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"sha256_password", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"client_ed25519", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"dialog", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"mysql_clear_password", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"pvio_socket", MARIADB_CLIENT_PVIO_PLUGIN},
#if MARIADB_PACKAGE_VERSION_ID >= 30400
        {"zlib", MARIADB_CLIENT_COMPRESSION_PLUGIN},
#endif
#ifdef _WIN32
        {"auth_gssapi_client", MYSQL_CLIENT_AUTHENTICATION_PLUGIN},
        {"pvio_npipe", MARIADB_CLIENT_PVIO_PLUGIN},
        {"pvio_shmem", MARIADB_CLIENT_PVIO_PLUGIN},
#endif
    };
    printf("built-in plugins:");
    for (size_t i = 0; i < sizeof plugins / sizeof plugins[0]; i++) {
        struct st_mysql_client_plugin *p =
            mysql_client_find_plugin(m, plugins[i].name, plugins[i].type);
        if (p == NULL || strcmp(p->name, plugins[i].name) != 0) {
            printf("\n");
            fail(plugins[i].name, m);
        } else printf(" %s", p->name);
    }
    printf("\n");
#if MARIADB_PACKAGE_VERSION_ID >= 30400
    /* parsec is not built in (slice13 D437, D439): with the plugin
       directory above it cannot be loaded either */
    if (mysql_client_find_plugin(m, "parsec", MYSQL_CLIENT_AUTHENTICATION_PLUGIN) != NULL)
        fail("parsec is built in", NULL);
    else printf("parsec: not built in\n");
#endif

    /* SSL settings: require TLS, verify the server certificate, TLS 1.2+
       (the CA file does not exist; nothing reads it before a handshake) */
    my_bool on = 1;
    unsigned int timeout = 5;
    if (mysql_options(m, MYSQL_OPT_SSL_ENFORCE, &on) != 0
        || mysql_options(m, MYSQL_OPT_SSL_VERIFY_SERVER_CERT, &on) != 0
        || mysql_options(m, MYSQL_OPT_SSL_CA, "zig-libs-no-such-ca.pem") != 0
        || mysql_options(m, MARIADB_OPT_TLS_VERSION, "TLSv1.2,TLSv1.3") != 0
        || mysql_options(m, MYSQL_OPT_SSL_CIPHER, "ECDHE-RSA-AES256-GCM-SHA384") != 0
        || mysql_options(m, MYSQL_OPT_CONNECT_TIMEOUT, &timeout) != 0
        || mysql_options(m, MYSQL_DEFAULT_AUTH, "caching_sha2_password") != 0)
        fail("mysql_options (SSL)", m);
    else printf("SSL options set\n");

    /* port 1 on the loopback: nothing listens there, so the client must
       give up with a connection error, not hang or crash */
    time_t t0 = time(NULL);
    if (mysql_real_connect(m, "127.0.0.1", "u", "p", NULL, 1, NULL, 0) != NULL)
        fail("connected to 127.0.0.1:1", NULL);
    else {
        unsigned int e = mysql_errno(m);
        long dt = (long)(time(NULL) - t0);
        printf("connect 127.0.0.1:1: error %u (%s) after %lds, as expected\n",
               e, mysql_error(m), dt);
        if (e != CR_CONNECTION_ERROR && e != CR_CONN_HOST_ERROR)
            fail("connect error is not 2002/2003", NULL);
        if (dt > 30) fail("connect took longer than 30s", NULL);
    }
    mysql_close(m);

    /* escaping on a fresh handle (default character set utf8mb4) */
    m = mysql_init(NULL);
    const char from[] = "O'Re\"il\\ly\n\r\x1a\0end";
    char to[2 * sizeof from + 1];
    unsigned long n = mysql_real_escape_string(m, to, from, sizeof from - 1);
    const char want[] = "O\\'Re\\\"il\\\\ly\\n\\r\\Z\\0end";
    if (n != sizeof want - 1 || memcmp(to, want, n) != 0)
        fail("mysql_real_escape_string", NULL);
    else printf("escaped: %s\n", to);
    /* a multibyte UTF-8 character passes through unchanged */
    const char u8[] = "caf\xc3\xa9's";
    n = mysql_real_escape_string(m, to, u8, sizeof u8 - 1);
    if (n != sizeof u8 || strcmp(to, "caf\xc3\xa9\\'s") != 0)
        fail("mysql_real_escape_string (UTF-8)", NULL);
    mysql_close(m);
    mysql_library_end();

    if (!ok) return 1;
    printf("OK\n");
    return 0;
}

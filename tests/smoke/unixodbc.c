/* zig-unixodbc smoke test, no ODBC driver needed. Writes a temporary
   odbcinst.ini (one driver entry whose library does not exist) and
   odbc.ini (one system DSN on it), points ODBCSYSINI, ODBCINI and HOME
   at that directory (so no system or user file is read), then:
   SQLAllocHandle(SQL_HANDLE_ENV) and SQLSetEnvAttr(SQL_OV_ODBC3);
   SQLDrivers and SQLDriversW list the one driver, then SQL_NO_DATA;
   SQLDataSources lists the system DSN and no user DSN;
   SQLGetInstalledDrivers (odbcinst's API, inside libodbc.a) names the
   driver; SQLConnect to the DSN fails with the driver manager's error
   for a driver library it cannot open (libltdl's lt_dlopen ran), and to
   an unknown DSN with IM002; frees the handles, removes the files,
   prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sql.h>
#include <sqlext.h>
#include <odbcinst.h>

static int bad = 0;

#define FAIL(...) do { printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); bad++; } while (0)

static int write_file(const char *dir, const char *name, const char *text) {
    char path[512];
    snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "w");
    if (!f) return -1;
    fputs(text, f);
    return fclose(f);
}

/* the first diagnostic record of a handle: SQLSTATE and message */
static void first_diag(SQLSMALLINT type, SQLHANDLE h, char *state, char *msg, size_t msglen) {
    SQLINTEGER native = 0;
    SQLSMALLINT len = 0;
    state[0] = 0; msg[0] = 0;
    if (!SQL_SUCCEEDED(SQLGetDiagRec(type, h, 1, (SQLCHAR *)state, &native, (SQLCHAR *)msg, (SQLSMALLINT)msglen, &len)))
        strcpy(state, "none");
}

int main(void) {
    char dir[] = "/tmp/zig-unixodbc-smoke-XXXXXX";
    if (!mkdtemp(dir)) { printf("FAIL: mkdtemp\n"); return 1; }
    if (write_file(dir, "odbcinst.ini",
                   "[ZigSmokeDriver]\n"
                   "Description=a driver whose library does not exist\n"
                   "Driver=/nonexistent/zig-unixodbc/libzigsmoke.so\n") != 0 ||
        write_file(dir, "odbc.ini",
                   "[zigsmoke]\n"
                   "Driver=ZigSmokeDriver\n"
                   "Description=zig-unixodbc smoke DSN\n") != 0 ||
        write_file(dir, "user.ini", "") != 0) {
        printf("FAIL: cannot write the ini files in %s\n", dir);
        return 1;
    }
    char user_ini[512];
    snprintf(user_ini, sizeof user_ini, "%s/user.ini", dir);
    setenv("ODBCSYSINI", dir, 1);
    setenv("ODBCINI", user_ini, 1);
    setenv("HOME", dir, 1);
    unsetenv("ODBCINSTINI");

    SQLHENV env = SQL_NULL_HENV;
    if (!SQL_SUCCEEDED(SQLAllocHandle(SQL_HANDLE_ENV, SQL_NULL_HANDLE, &env))) {
        printf("FAIL: SQLAllocHandle(SQL_HANDLE_ENV)\n"); return 1;
    }
    if (!SQL_SUCCEEDED(SQLSetEnvAttr(env, SQL_ATTR_ODBC_VERSION, (SQLPOINTER)SQL_OV_ODBC3, 0)))
        FAIL("SQLSetEnvAttr(SQL_OV_ODBC3)");

    /* SQLDrivers: exactly the one driver, with its attributes */
    SQLCHAR desc[256], attr[512];
    SQLSMALLINT dlen = 0, alen = 0;
    SQLRETURN rc = SQLDrivers(env, SQL_FETCH_FIRST, desc, sizeof desc, &dlen, attr, sizeof attr, &alen);
    if (!SQL_SUCCEEDED(rc)) FAIL("SQLDrivers(SQL_FETCH_FIRST) returned %d", (int)rc);
    else if (strcmp((char *)desc, "ZigSmokeDriver") != 0) FAIL("SQLDrivers: driver '%s'", desc);
    else {
        int found = 0;
        for (const char *p = (const char *)attr; *p; p += strlen(p) + 1)
            if (strcmp(p, "Driver=/nonexistent/zig-unixodbc/libzigsmoke.so") == 0) found = 1;
        if (!found) FAIL("SQLDrivers: no Driver= attribute");
        else printf("SQLDrivers: %s\n", desc);
    }
    rc = SQLDrivers(env, SQL_FETCH_NEXT, desc, sizeof desc, &dlen, attr, sizeof attr, &alen);
    if (rc != SQL_NO_DATA) FAIL("SQLDrivers(SQL_FETCH_NEXT) returned %d, not SQL_NO_DATA", (int)rc);

    /* SQLDriversW: the same name in SQLWCHAR (unixODBC's 2-byte units) */
    SQLWCHAR wdesc[64], wattr[256];
    rc = SQLDriversW(env, SQL_FETCH_FIRST, wdesc, 64, &dlen, wattr, 256, &alen);
    if (!SQL_SUCCEEDED(rc)) FAIL("SQLDriversW returned %d", (int)rc);
    else {
        const char *want = "ZigSmokeDriver";
        size_t i = 0;
        while (want[i] && wdesc[i] == (SQLWCHAR)want[i]) i++;
        if (want[i] || wdesc[i]) FAIL("SQLDriversW: not ZigSmokeDriver");
        else printf("SQLDriversW: %d units, sizeof(SQLWCHAR) %d\n", (int)dlen, (int)sizeof(SQLWCHAR));
    }

    /* SQLDataSources: the system DSN, no user DSN */
    SQLCHAR dsn[128], ddesc[256];
    SQLSMALLINT nlen = 0;
    rc = SQLDataSources(env, SQL_FETCH_FIRST_SYSTEM, dsn, sizeof dsn, &nlen, ddesc, sizeof ddesc, &dlen);
    if (!SQL_SUCCEEDED(rc)) FAIL("SQLDataSources(SQL_FETCH_FIRST_SYSTEM) returned %d", (int)rc);
    else if (strcmp((char *)dsn, "zigsmoke") != 0 || strcmp((char *)ddesc, "ZigSmokeDriver") != 0)
        FAIL("SQLDataSources: '%s' '%s'", dsn, ddesc);
    else printf("SQLDataSources: %s (%s)\n", dsn, ddesc);
    rc = SQLDataSources(env, SQL_FETCH_NEXT, dsn, sizeof dsn, &nlen, ddesc, sizeof ddesc, &dlen);
    if (rc != SQL_NO_DATA) FAIL("SQLDataSources(SQL_FETCH_NEXT) returned %d, not SQL_NO_DATA", (int)rc);
    rc = SQLDataSources(env, SQL_FETCH_FIRST_USER, dsn, sizeof dsn, &nlen, ddesc, sizeof ddesc, &dlen);
    if (rc != SQL_NO_DATA) FAIL("SQLDataSources(SQL_FETCH_FIRST_USER) returned %d, not SQL_NO_DATA", (int)rc);

    /* odbcinst's API from libodbc.a */
    char drivers[256];
    memset(drivers, 0, sizeof drivers);
    if (!SQLGetInstalledDrivers(drivers, sizeof drivers, NULL)) FAIL("SQLGetInstalledDrivers");
    else if (strcmp(drivers, "ZigSmokeDriver") != 0 || drivers[strlen(drivers) + 1] != 0)
        FAIL("SQLGetInstalledDrivers: '%s'", drivers);
    else printf("SQLGetInstalledDrivers: %s\n", drivers);

    /* SQLConnect: the DSN's driver library does not exist (lt_dlopen
       fails), then a DSN that does not exist */
    SQLHDBC dbc = SQL_NULL_HDBC;
    if (!SQL_SUCCEEDED(SQLAllocHandle(SQL_HANDLE_DBC, env, &dbc))) FAIL("SQLAllocHandle(SQL_HANDLE_DBC)");
    else {
        char state[6], msg[512];
        rc = SQLConnect(dbc, (SQLCHAR *)"zigsmoke", SQL_NTS, NULL, 0, NULL, 0);
        first_diag(SQL_HANDLE_DBC, dbc, state, msg, sizeof msg);
        if (rc != SQL_ERROR) FAIL("SQLConnect(zigsmoke) returned %d, not SQL_ERROR", (int)rc);
        else if (!strstr(msg, "Can't open lib") || !strstr(msg, "libzigsmoke.so"))
            FAIL("SQLConnect(zigsmoke): [%s] %s", state, msg);
        else printf("SQLConnect(zigsmoke): [%s] %s\n", state, msg);
        rc = SQLConnect(dbc, (SQLCHAR *)"zig_no_such_dsn", SQL_NTS, NULL, 0, NULL, 0);
        first_diag(SQL_HANDLE_DBC, dbc, state, msg, sizeof msg);
        if (rc != SQL_ERROR || strcmp(state, "IM002") != 0)
            FAIL("SQLConnect(zig_no_such_dsn) returned %d: [%s] %s", (int)rc, state, msg);
        else printf("SQLConnect(zig_no_such_dsn): [%s] %s\n", state, msg);
        if (!SQL_SUCCEEDED(SQLFreeHandle(SQL_HANDLE_DBC, dbc))) FAIL("SQLFreeHandle(SQL_HANDLE_DBC)");
    }
    if (!SQL_SUCCEEDED(SQLFreeHandle(SQL_HANDLE_ENV, env))) FAIL("SQLFreeHandle(SQL_HANDLE_ENV)");

    char path[512];
    const char *names[] = {"odbcinst.ini", "odbc.ini", "user.ini"};
    for (int i = 0; i < 3; i++) { snprintf(path, sizeof path, "%s/%s", dir, names[i]); unlink(path); }
    rmdir(dir);
    if (bad) return 1;
    printf("OK\n");
    return 0;
}

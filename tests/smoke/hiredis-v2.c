/* zig-hiredis smoke test, with the include style redux uses (<hiredis.h>
   through hiredis.pc's -I${includedir}/hiredis): the version macros, the
   command formatter against the RESP bytes it must write, the reply reader
   on an array reply, a refused connection on 127.0.0.1 port 1 (through
   Winsock on Windows; an error, not a crash), and hiredis_ssl: OpenSSL
   initialised and an SSL context made from the Windows root certificate
   store ("wincert", crypt32) on Windows, from OpenSSL's default verify
   paths (no CA file or dir given: zig-openssl's $CONDA_PREFIX/system
   lookup, slice7 D187) on linux and macOS. No network; prints OK.
   tests/smoke/hiredis.c is the Windows-only predecessor (published
   Windows packages carry it, slice7 BRIEF). */
#include <stdio.h>
#include <string.h>
#include <hiredis.h>
#include <hiredis_ssl.h>

int main(void) {
    int ok = 1;
    printf("hiredis %d.%d.%d\n", HIREDIS_MAJOR, HIREDIS_MINOR, HIREDIS_PATCH);

    char *cmd = NULL;
    int n = redisFormatCommand(&cmd, "SET %s %d", "key", 42);
    const char *want = "*3\r\n$3\r\nSET\r\n$3\r\nkey\r\n$2\r\n42\r\n";
    if (n != (int)strlen(want) || memcmp(cmd, want, n) != 0) {
        printf("FAIL: redisFormatCommand (%d bytes)\n", n);
        ok = 0;
    }
    redisFreeCommand(cmd);

    redisReader *r = redisReaderCreate();
    const char *resp = "*2\r\n$3\r\nfoo\r\n:42\r\n";
    void *reply = NULL;
    if (redisReaderFeed(r, resp, strlen(resp)) != REDIS_OK
        || redisReaderGetReply(r, &reply) != REDIS_OK || reply == NULL) {
        printf("FAIL: reader\n");
        ok = 0;
    } else {
        redisReply *a = reply;
        if (a->type != REDIS_REPLY_ARRAY || a->elements != 2
            || a->element[0]->type != REDIS_REPLY_STRING
            || strcmp(a->element[0]->str, "foo") != 0
            || a->element[1]->type != REDIS_REPLY_INTEGER
            || a->element[1]->integer != 42) {
            printf("FAIL: reply contents\n");
            ok = 0;
        } else printf("reader: [\"foo\", 42]\n");
        freeReplyObject(reply);
    }
    redisReaderFree(r);

    struct timeval tv = {1, 0};
    redisContext *c = redisConnectWithTimeout("127.0.0.1", 1, tv);
    if (c == NULL) {
        printf("FAIL: redisConnectWithTimeout returned NULL\n");
        ok = 0;
    } else {
        if (!c->err) {
            printf("FAIL: connected to 127.0.0.1:1\n");
            ok = 0;
        } else printf("connect 127.0.0.1:1: error %d (%s), as expected\n", c->err, c->errstr);
        redisFree(c);
    }

    if (redisInitOpenSSL() != REDIS_OK) {
        printf("FAIL: redisInitOpenSSL\n");
        ok = 0;
    }
    redisSSLContextError e = REDIS_SSL_CTX_NONE;
#ifdef _WIN32
    const char *cacert = "wincert", *where = "the Windows root store";
#else
    const char *cacert = NULL, *where = "OpenSSL's default verify paths";
#endif
    redisSSLContext *s = redisCreateSSLContext(cacert, NULL, NULL, NULL, "example.com", &e);
    if (s == NULL) {
        printf("FAIL: redisCreateSSLContext(%s): %s\n", cacert ? cacert : "NULL", redisSSLContextGetError(e));
        ok = 0;
    } else {
        printf("SSL context from %s: ok\n", where);
        redisFreeSSLContext(s);
    }

    if (!ok) return 1;
    printf("OK\n");
    return 0;
}

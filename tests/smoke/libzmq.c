/* zig-libzmq smoke test, in C through zmq.h (the C API R packages call;
   libzmq.pc's -lc++ brings the C++ runtime): the library version against
   the header, zmq_has("curve"), an inproc PAIR and an inproc REQ/REP round
   trip, a CURVE key pair (libsodium) whose public key zmq_curve_public
   derives again, a Z85 round trip, and a CURVE-secured REQ/REP over tcp on
   127.0.0.1 with an ephemeral port (bind "tcp://127.0.0.1:*", connect to
   ZMQ_LAST_ENDPOINT) in one process. Receive timeouts, so a failure exits
   instead of hanging. Offline; prints OK. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <zmq.h>

static int fail(const char *what) {
    printf("FAIL: %s: %s\n", what, zmq_strerror(zmq_errno()));
    return 0;
}

/* send `msg` on a, receive it on b, then send `reply` on b and receive it
   on a (PAIR and REQ/REP both allow that order) */
static int round_trip(void *a, void *b, const char *msg, const char *reply) {
    char buf[64];
    int n;
    if (zmq_send(a, msg, strlen(msg), 0) < 0) return fail("send");
    n = zmq_recv(b, buf, sizeof buf - 1, 0);
    if (n < 0) return fail("recv");
    buf[n] = 0;
    if (strcmp(buf, msg) != 0) { printf("FAIL: got '%s', want '%s'\n", buf, msg); return 0; }
    if (zmq_send(b, reply, strlen(reply), 0) < 0) return fail("send reply");
    n = zmq_recv(a, buf, sizeof buf - 1, 0);
    if (n < 0) return fail("recv reply");
    buf[n] = 0;
    if (strcmp(buf, reply) != 0) { printf("FAIL: got '%s', want '%s'\n", buf, reply); return 0; }
    return 1;
}

static void *sock(void *ctx, int type) {
    void *s = zmq_socket(ctx, type);
    int ms = 5000, zero = 0;
    if (s) {
        zmq_setsockopt(s, ZMQ_RCVTIMEO, &ms, sizeof ms);
        zmq_setsockopt(s, ZMQ_SNDTIMEO, &ms, sizeof ms);
        zmq_setsockopt(s, ZMQ_LINGER, &zero, sizeof zero);
    }
    return s;
}

int main(void) {
    int major, minor, patch, ok = 1;
    zmq_version(&major, &minor, &patch);
    printf("libzmq %d.%d.%d (header %d.%d.%d)\n", major, minor, patch,
           ZMQ_VERSION_MAJOR, ZMQ_VERSION_MINOR, ZMQ_VERSION_PATCH);
    if (major != ZMQ_VERSION_MAJOR || minor != ZMQ_VERSION_MINOR || patch != ZMQ_VERSION_PATCH) {
        printf("FAIL: library and header versions differ\n");
        return 1;
    }
    if (!zmq_has("curve")) { printf("FAIL: no CURVE support\n"); return 1; }
    printf("has: curve=%d ipc=%d draft=%d\n", zmq_has("curve"), zmq_has("ipc"), zmq_has("draft"));

    void *ctx = zmq_ctx_new();
    if (!ctx) { fail("zmq_ctx_new"); return 1; }

    /* inproc PAIR */
    void *p1 = sock(ctx, ZMQ_PAIR), *p2 = sock(ctx, ZMQ_PAIR);
    if (!p1 || !p2 || zmq_bind(p1, "inproc://pair") != 0 || zmq_connect(p2, "inproc://pair") != 0)
        ok = fail("inproc PAIR setup");
    else if (round_trip(p2, p1, "pair-ping", "pair-pong"))
        printf("inproc PAIR: ok\n");
    else ok = 0;
    zmq_close(p1); zmq_close(p2);

    /* inproc REQ/REP */
    void *rep = sock(ctx, ZMQ_REP), *req = sock(ctx, ZMQ_REQ);
    if (!rep || !req || zmq_bind(rep, "inproc://reqrep") != 0 || zmq_connect(req, "inproc://reqrep") != 0)
        ok = fail("inproc REQ/REP setup");
    else if (round_trip(req, rep, "hello", "world"))
        printf("inproc REQ/REP: ok\n");
    else ok = 0;
    zmq_close(rep); zmq_close(req);

    /* CURVE keys (libsodium's crypto_box_keypair) and Z85 */
    char spub[41], ssec[41], cpub[41], csec[41], again[41];
    if (zmq_curve_keypair(spub, ssec) != 0 || zmq_curve_keypair(cpub, csec) != 0) {
        fail("zmq_curve_keypair");
        return 1;
    }
    if (zmq_curve_public(again, ssec) != 0 || strcmp(again, spub) != 0) {
        printf("FAIL: zmq_curve_public does not give the key pair's public key\n");
        ok = 0;
    } else if (strcmp(spub, cpub) == 0) {
        printf("FAIL: two key pairs are equal\n");
        ok = 0;
    } else printf("curve keypair: %s\n", spub);
    uint8_t raw[32];
    char z85[41];
    if (!zmq_z85_decode(raw, spub) || !zmq_z85_encode(z85, raw, 32) || strcmp(z85, spub) != 0) {
        printf("FAIL: Z85 round trip\n");
        ok = 0;
    }

    /* CURVE REQ/REP over tcp on loopback, ephemeral port */
    void *srv = sock(ctx, ZMQ_REP), *cli = sock(ctx, ZMQ_REQ);
    int one = 1;
    char ep[256];
    size_t eplen = sizeof ep;
    if (!srv || !cli
        || zmq_setsockopt(srv, ZMQ_CURVE_SERVER, &one, sizeof one) != 0
        || zmq_setsockopt(srv, ZMQ_CURVE_SECRETKEY, ssec, 40) != 0
        || zmq_bind(srv, "tcp://127.0.0.1:*") != 0
        || zmq_getsockopt(srv, ZMQ_LAST_ENDPOINT, ep, &eplen) != 0
        || zmq_setsockopt(cli, ZMQ_CURVE_SERVERKEY, spub, 40) != 0
        || zmq_setsockopt(cli, ZMQ_CURVE_PUBLICKEY, cpub, 40) != 0
        || zmq_setsockopt(cli, ZMQ_CURVE_SECRETKEY, csec, 40) != 0
        || zmq_connect(cli, ep) != 0)
        ok = fail("tcp CURVE setup");
    else if (round_trip(cli, srv, "secret-ping", "secret-pong"))
        printf("tcp CURVE REQ/REP on %s: ok\n", ep);
    else ok = 0;
    zmq_close(srv); zmq_close(cli);

    zmq_ctx_term(ctx);
    if (!ok) return 1;
    printf("OK\n");
    return 0;
}

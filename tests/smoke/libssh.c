/* zig-libssh smoke test: the library version against the header, a
   session that accepts zlib compression (zig-zlib), the
   chacha20-poly1305 cipher and curve25519 key exchange (OpenSSL backend,
   slice4 D141), and Ed25519 and ECDSA P-256 key generation and export
   through OpenSSL. No network; prints OK. */
#include <stdio.h>
#include <string.h>
#include <libssh/libssh.h>

static int set(ssh_session s, enum ssh_options_e o, const char *v, const char *what) {
    int rc = ssh_options_set(s, o, v);
    printf("%s=%s: %s\n", what, v, rc == SSH_OK ? "ok" : ssh_get_error(s));
    return rc == SSH_OK;
}

static int keygen(enum ssh_keytypes_e t, int bits, const char *name) {
    ssh_key k = NULL;
    char *b64 = NULL;
    if (ssh_pki_generate(t, bits, &k) != SSH_OK || !k) {
        printf("FAIL: ssh_pki_generate(%s)\n", name);
        return 0;
    }
    if (ssh_pki_export_pubkey_base64(k, &b64) != SSH_OK || !b64 || strlen(b64) < 40) {
        printf("FAIL: ssh_pki_export_pubkey_base64(%s)\n", name);
        ssh_key_free(k);
        return 0;
    }
    printf("%s: %s key, %zu base64 chars\n", name, ssh_key_type_to_char(ssh_key_type(k)), strlen(b64));
    ssh_string_free_char(b64);
    ssh_key_free(k);
    return 1;
}

int main(void) {
    const char *v = ssh_version(0);
    printf("libssh %s (header %s)\n", v ? v : "(null)", SSH_STRINGIFY(LIBSSH_VERSION));
    if (!v || ssh_version(SSH_VERSION_INT(LIBSSH_VERSION_MAJOR, LIBSSH_VERSION_MINOR, LIBSSH_VERSION_MICRO)) == NULL) {
        printf("FAIL: library older than the header\n");
        return 1;
    }
    if (strstr(v, "openssl") == NULL || strstr(v, "zlib") == NULL) {
        printf("FAIL: not the OpenSSL backend with zlib: %s\n", v);
        return 1;
    }
    if (ssh_init() != SSH_OK) { printf("FAIL: ssh_init\n"); return 1; }
    ssh_session s = ssh_new();
    if (!s) { printf("FAIL: ssh_new\n"); return 1; }
    int ok = set(s, SSH_OPTIONS_HOST, "example.org", "host")
        & set(s, SSH_OPTIONS_COMPRESSION_C_S, "zlib@openssh.com", "compression")
        & set(s, SSH_OPTIONS_CIPHERS_C_S, "chacha20-poly1305@openssh.com", "cipher")
        & set(s, SSH_OPTIONS_KEY_EXCHANGE, "curve25519-sha256", "kex")
        & set(s, SSH_OPTIONS_HOSTKEYS, "ssh-ed25519,ecdsa-sha2-nistp256", "hostkeys");
    char *host = NULL;
    if (ssh_options_get(s, SSH_OPTIONS_HOST, &host) != SSH_OK || !host || strcmp(host, "example.org") != 0) {
        printf("FAIL: ssh_options_get(HOST)\n");
        ok = 0;
    }
    ssh_string_free_char(host);
    ssh_free(s);
    ok &= keygen(SSH_KEYTYPE_ED25519, 0, "ed25519");
    ok &= keygen(SSH_KEYTYPE_ECDSA_P256, 0, "ecdsa-p256");
    ssh_finalize();
    if (!ok) return 1;
    printf("OK\n");
    return 0;
}

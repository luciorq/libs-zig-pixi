/* zig-libgit2 smoke test: the library version against the header; the
   SSH (libssh2), HTTPS (WinHTTP on Windows, OpenSSL on linux and macOS)
   and threads features with their backends; a new repository in the working directory with a blob, a
   tree and a commit (zlib) read back; a config lookup by regular
   expression (PCRE2). No network; prints OK. tests/smoke/libgit2.c is
   the Windows-only predecessor (published Windows packages carry it,
   slice7 BRIEF). */
#include <stdio.h>
#include <string.h>
#include <git2.h>

static int check(int rc, const char *what) {
    if (rc < 0) {
        const git_error *e = git_error_last();
        printf("FAIL: %s: %d %s\n", what, rc, e && e->message ? e->message : "");
        return 0;
    }
    return 1;
}

static int count_cb(const git_config_entry *e, void *payload) {
    printf("config %s=%s\n", e->name, e->value);
    (*(int *)payload)++;
    return 0;
}

int main(void) {
    int maj, min, rev;
    if (git_libgit2_init() < 1) { printf("FAIL: git_libgit2_init\n"); return 1; }
    git_libgit2_version(&maj, &min, &rev);
    printf("libgit2 %d.%d.%d (header %s)\n", maj, min, rev, LIBGIT2_VERSION);
    if (maj != LIBGIT2_VERSION_MAJOR || min != LIBGIT2_VERSION_MINOR || rev != LIBGIT2_VERSION_REVISION) {
        printf("FAIL: library and header versions differ\n");
        return 1;
    }
    int f = git_libgit2_features();
    const char *ssh = git_libgit2_feature_backend(GIT_FEATURE_SSH);
    const char *https = git_libgit2_feature_backend(GIT_FEATURE_HTTPS);
    const char *regex = git_libgit2_feature_backend(GIT_FEATURE_REGEX);
    const char *comp = git_libgit2_feature_backend(GIT_FEATURE_COMPRESSION);
    printf("features: ssh %s, https %s, threads %d, regex %s, compression %s\n",
           ssh ? ssh : "-", https ? https : "-", !!(f & GIT_FEATURE_THREADS),
           regex ? regex : "-", comp ? comp : "-");
#ifdef _WIN32
    const char *want_https = "winhttp";
#else
    const char *want_https = "openssl";
#endif
    if (!(f & GIT_FEATURE_SSH) || !(f & GIT_FEATURE_HTTPS) || !(f & GIT_FEATURE_THREADS) ||
        !ssh || strcmp(ssh, "libssh2") != 0 || !https || strcmp(https, want_https) != 0 ||
        !regex || strcmp(regex, "pcre2") != 0 || !comp || strcmp(comp, "zlib") != 0) {
        printf("FAIL: want ssh libssh2, https %s, threads, regex pcre2, compression zlib\n", want_https);
        return 1;
    }

    git_repository *repo = NULL;
    if (!check(git_repository_init(&repo, "libgit2-smoke-repo", 0), "git_repository_init")) return 1;
    git_oid blob, tree_id, commit_id;
    const char *text = "hello from zig-libgit2\n";
    if (!check(git_blob_create_from_buffer(&blob, repo, text, strlen(text)), "git_blob_create_from_buffer")) return 1;
    git_treebuilder *tb = NULL;
    if (!check(git_treebuilder_new(&tb, repo, NULL), "git_treebuilder_new")) return 1;
    if (!check(git_treebuilder_insert(NULL, tb, "README", &blob, GIT_FILEMODE_BLOB), "git_treebuilder_insert")) return 1;
    if (!check(git_treebuilder_write(&tree_id, tb), "git_treebuilder_write")) return 1;
    git_treebuilder_free(tb);
    git_tree *tree = NULL;
    git_signature *sig = NULL;
    if (!check(git_tree_lookup(&tree, repo, &tree_id), "git_tree_lookup")) return 1;
    if (!check(git_signature_new(&sig, "zig", "zig@example.org", 1700000000, 0), "git_signature_new")) return 1;
    if (!check(git_commit_create_v(&commit_id, repo, "HEAD", sig, sig, NULL, "smoke\n", tree, 0), "git_commit_create_v")) return 1;
    git_blob *b = NULL;
    if (!check(git_blob_lookup(&b, repo, &blob), "git_blob_lookup")) return 1;
    if (git_blob_rawsize(b) != (git_object_size_t)strlen(text) || memcmp(git_blob_rawcontent(b), text, strlen(text)) != 0) {
        printf("FAIL: blob read back differs\n");
        return 1;
    }
    char hex[GIT_OID_MAX_HEXSIZE + 1];
    git_oid_tostr(hex, sizeof hex, &commit_id);
    printf("commit %s\n", hex);
    git_blob_free(b);
    git_tree_free(tree);
    git_signature_free(sig);

    git_config *cfg = NULL;
    if (!check(git_repository_config(&cfg, repo), "git_repository_config")) return 1;
    git_config_set_string(cfg, "smoke.alpha", "1");
    git_config_set_string(cfg, "smoke.beta", "2");
    git_config_set_string(cfg, "other.alpha", "3");
    int n = 0;
    if (!check(git_config_foreach_match(cfg, "^smoke\\.(alpha|beta)$", count_cb, &n), "git_config_foreach_match")) return 1;
    if (n != 2) { printf("FAIL: regex matched %d entries, want 2\n", n); return 1; }
    git_config_free(cfg);
    git_repository_free(repo);
    git_libgit2_shutdown();
    printf("OK\n");
    return 0;
}

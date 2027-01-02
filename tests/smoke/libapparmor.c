/* zig-libapparmor smoke test: the calls CRAN's RAppArmor and unix make
   (aa_is_enabled, aa_getcon, aa_find_mountpoint; aa_change_profile and
   aa_change_hat are linked, not called: they would change the test's own
   confinement; so are change_hat and aa_query_label, patch 0002's
   aliases), whose answers depend on the kernel and are printed
   without a verdict; then the parts that do not: aa_splitcon on fixed
   labels, and the audit log parser (bison's grammar.y, flex's
   scanner.l) on upstream's test record avc_audit_01. Includes <sys/apparmor.h> by
   name, the header RAppArmor's and unix's configure look for. Prints
   OK. */
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/apparmor.h>
#include <aalogparse/aalogparse.h>

int main(void) {
    int bad = 0;

    /* kernel dependent: printed only */
    int en = aa_is_enabled();
    printf("aa_is_enabled: %d (%s)\n", en, en ? "yes" : strerror(errno));
    char *label = NULL, *mode = NULL;
    if (aa_getcon(&label, &mode) >= 0) {
        printf("aa_getcon: %s (%s)\n", label, mode ? mode : "no mode");
        free(label);
    } else printf("aa_getcon: %s\n", strerror(errno));
    char *mnt = NULL;
    if (aa_find_mountpoint(&mnt) == 0) { printf("aa_find_mountpoint: %s\n", mnt); free(mnt); }
    else printf("aa_find_mountpoint: %s\n", strerror(errno));
    /* linked: RAppArmor's confinement calls, and the two names kernel.c
       defines by symbol version in the shared library (change_hat,
       aa_query_label; plain aliases in the archive) */
    volatile void *keep[] = { (void *)aa_change_profile, (void *)aa_change_hat, (void *)(change_hat),
                              (void *)aa_query_label };
    (void)keep;

    /* aa_splitcon: "<label> (<mode>)" and the unconfined label */
    char c1[] = "/usr/bin/R (enforce)";
    char *m1 = NULL;
    char *l1 = aa_splitcon(c1, &m1);
    if (!l1 || strcmp(l1, "/usr/bin/R") != 0 || !m1 || strcmp(m1, "enforce") != 0) {
        printf("FAIL: aa_splitcon(\"/usr/bin/R (enforce)\")\n");
        bad++;
    } else printf("aa_splitcon: /usr/bin/R, enforce\n");
    char c2[] = "unconfined";
    char *m2 = (char *)"x";
    char *l2 = aa_splitcon(c2, &m2);
    if (!l2 || strcmp(l2, "unconfined") != 0 || m2 != NULL) {
        printf("FAIL: aa_splitcon(\"unconfined\")\n");
        bad++;
    } else printf("aa_splitcon: unconfined, no mode\n");

    /* the log parser */
    /* upstream's testsuite/test_multi/avc_audit_01.in and its .out */
    char rec[] = "type=AVC msg=audit(1279948288.415:39): apparmor=\"DENIED\" "
                 "operation=\"open\" parent=12332 profile=\"/usr/sbin/cupsd\" "
                 "name=\"/home/user/.ssh/\" pid=12333 comm=\"ls\" requested_mask=\"r\" "
                 "denied_mask=\"r\" fsuid=0 ouid=1000";
    aa_log_record *r = parse_record(rec);
    if (!r) { printf("FAIL: parse_record returned NULL\n"); bad++; }
    else {
        if (r->event != AA_RECORD_DENIED || !r->profile || strcmp(r->profile, "/usr/sbin/cupsd") != 0 ||
            !r->name || strcmp(r->name, "/home/user/.ssh/") != 0 || !r->operation ||
            strcmp(r->operation, "open") != 0 || r->pid != 12333 || !r->denied_mask ||
            strcmp(r->denied_mask, "r") != 0) {
            printf("FAIL: parse_record: event %d profile %s name %s operation %s pid %lu\n", (int)r->event,
                   r->profile ? r->profile : "(null)", r->name ? r->name : "(null)",
                   r->operation ? r->operation : "(null)", r->pid);
            bad++;
        } else printf("parse_record: DENIED open /home/user/.ssh/ by /usr/sbin/cupsd, pid 12333\n");
        free_record(r);
    }

    if (bad) return 1;
    printf("OK\n");
    return 0;
}

/* What a system's GSS-API library has and does for HTTP's Negotiate, loaded
   with dlopen and without its headers, as ooSockets would do.
       gss libs            which libraries load, their mechanisms, the functions
       gss LIB TEST        one test, one line (see tests below)
   KRB5_CONFIG, KRB5CCNAME and KRB5_KTNAME come from run.sh. */
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

typedef uint32_t OM;
#if defined(__APPLE__) && (defined(__i386__) || defined(__x86_64__))
#pragma pack(push, 2)                          /* as Apple's own header does */
#endif
typedef struct { OM length; void *elements; } Oid;
typedef struct { size_t count; Oid *elements; } OidSet;
typedef struct { size_t length; void *value; } Buf;
typedef struct { OM initType; Buf init; OM accType; Buf acc; Buf app; } Bind;
#if defined(__APPLE__) && (defined(__i386__) || defined(__x86_64__))
#pragma pack(pop)
#endif

static Oid KRB5 = { 9, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x02" };
static Oid SPNEGO = { 6, (void *)"\x2b\x06\x01\x05\x05\x02" };
static Oid HOSTBASED = { 10, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x01\x04" };
static Oid PRINCIPAL = { 10, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x02\x01" };
static Oid USERNAME = { 10, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x01\x01" };

#define FUNCTIONS \
 X(gss_import_name, OM, (OM *, Buf *, Oid *, void **)) \
 X(gss_release_name, OM, (OM *, void **)) \
 X(gss_display_name, OM, (OM *, void *, Buf *, Oid **)) \
 X(gss_acquire_cred, OM, (OM *, void *, OM, OidSet *, int, void **, OidSet **, OM *)) \
 X(gss_acquire_cred_with_password, OM, (OM *, void *, Buf *, OM, OidSet *, int, void **, OidSet **, OM *)) \
 X(gss_release_cred, OM, (OM *, void **)) \
 X(gss_init_sec_context, OM, (OM *, void *, void **, void *, Oid *, OM, OM, Bind *, Buf *, Oid **, Buf *, OM *, OM *)) \
 X(gss_accept_sec_context, OM, (OM *, void **, void *, Buf *, Bind *, void **, Oid **, Buf *, OM *, OM *, void **)) \
 X(gss_delete_sec_context, OM, (OM *, void **, Buf *)) \
 X(gss_display_status, OM, (OM *, OM, int, Oid *, OM *, Buf *)) \
 X(gss_release_buffer, OM, (OM *, Buf *)) \
 X(gss_indicate_mechs, OM, (OM *, OidSet **)) \
 X(gss_set_neg_mechs, OM, (OM *, void *, OidSet *))
#define X(n, r, a) static r (*n) a;
FUNCTIONS
#undef X

static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec * 1e3 + t.tv_usec / 1e3; }

static void load(void *h, int say)
{
#define X(n, r, a) *(void **)&n = dlsym(h, #n); if (say && !n) printf("    without %s\n", #n);
    FUNCTIONS
#undef X
}

static void why(OM major, OM minor, Oid *mech)
{
    int k;
    for (k = 1; k <= 2; k++) {
        OM more = 0, m; int n = 0;
        do {
            Buf b = { 0, 0 };
            if (gss_display_status(&m, k == 1 ? major : minor, k, k == 1 ? 0 : mech, &more, &b) >> 16) break;
            printf(" | %.*s", (int)b.length, (char *)b.value);
            gss_release_buffer(&m, &b);
        } while (more && ++n < 4);
    }
    printf(" [%08x %08x]\n", (unsigned)major, (unsigned)minor);
}

static const char *LIBS[] = {
#ifdef __APPLE__
    "/System/Library/Frameworks/GSS.framework/GSS", "/usr/lib/libgssapi_krb5.dylib", "libgssapi_krb5.dylib",
#endif
    "libgssapi_krb5.so.2", "libgssapi_krb5.so", "libgssapi.so.4", "libgssapi.so.3", "libgssapi.so.2",
    "libgssapi.so.1", "libgssapi.so", "libgss.so.1", "libgss.so",
    "/usr/local/lib/libgssapi_krb5.so.2", "/usr/local/heimdal/lib/libgssapi.so", "/usr/local/lib/heimdal/libgssapi.so.3",
    "/usr/pkg/lib/libgssapi_krb5.so.2", 0 };

static int libs(void)
{
    int i; size_t k, j;
    for (i = 0; LIBS[i]; i++) {
        void *h = dlopen(LIBS[i], RTLD_NOW | RTLD_LOCAL);
        OM m; OidSet *s = 0;
        if (!h) continue;
        printf("  loads: %s\n", LIBS[i]);
        load(h, 1);
        if (gss_indicate_mechs && !(gss_indicate_mechs(&m, &s) >> 16) && s) {
            printf("    mechanisms:");
            for (k = 0; k < s->count; k++) {
                printf(" ");
                if (s->elements[k].length > 40) { printf("(bad layout)"); break; }
                for (j = 0; j < s->elements[k].length; j++) printf("%02x", ((unsigned char *)s->elements[k].elements)[j]);
            }
            printf("\n");
        }
    }
    return 0;
}

/* tests: cc-spnego, cc-krb5: the ticket of KRB5CCNAME; pw-krb5, pw-spnego (the
   credential for SPNEGO too), pw-mixed (the credential for krb5, the context SPNEGO), pw-any (no mechanism named),
   pw-wrong; unknown (a proxy the KDC has not); address; bind, bind-wrong. */
int main(int argc, char **argv)
{
    void *h, *name = 0, *cred = 0, *ctx = 0, *sctx = 0, *src = 0, *user = 0;
    OM major, minor = 0, flags = 0, m, lack; Buf b, in = { 0, 0 }, out = { 0, 0 }, reply = { 0, 0 };
    const char *t, *spn = "HTTP@proxy.example.test"; Oid *mech = &SPNEGO, *type = &HOSTBASED; double t0;
    Bind mine, other, *cb = 0, *scb = 0; OidSet krb = { 1, &KRB5 }, spn2 = { 1, &SPNEGO };
    setvbuf(stdout, 0, _IOLBF, 0);
    if (argc == 2) return libs();
    h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL); t = argv[2];
    if (!h) { printf("  no library: %s\n", dlerror()); return 1; }
    load(h, 0);
    printf("  %-11s", t);
    if (strstr(t, "krb5")) mech = &KRB5;
    if (!strcmp(t, "unknown")) spn = "HTTP@other.example.test";
    if (!strcmp(t, "address")) spn = "HTTP@127.0.0.1";
    /* the name as Kerberos writes it: nothing to look up in the DNS */
    if (strstr(t, "-princ")) { spn = "HTTP/proxy.example.test"; type = &PRINCIPAL; }
    if (!strcmp(t, "no-princ-krb5")) spn = "HTTP/other.example.test";
    if (!strncmp(t, "bind", 4)) {
        memset(&mine, 0, sizeof mine); mine.app.value = (void *)"tls-server-end-point:0123456789"; mine.app.length = 31;
        other = mine; other.app.length = 30;
        cb = &mine; scb = strstr(t, "wrong") ? &other : &mine;
    }
    b.value = (void *)spn; b.length = strlen(spn);
    major = gss_import_name(&minor, &b, type, &name);
    if (major >> 16) { printf("import_name"); why(major, minor, mech); return 1; }
    if (!strncmp(t, "pw-", 3)) {
        Buf pw = { 11, (void *)"secret-test" };
        if (!gss_acquire_cred_with_password) { printf("no gss_acquire_cred_with_password\n"); return 1; }
        if (!strcmp(t, "pw-wrong")) pw.length = 5;
        b.value = (void *)"ana@EXAMPLE.TEST"; b.length = 16;
        major = gss_import_name(&minor, &b, &USERNAME, &user);
        if (major >> 16) { printf("import user"); why(major, minor, mech); return 1; }
        t0 = now();
        major = gss_acquire_cred_with_password(&minor, user, &pw, 0xffffffffu, !strcmp(t, "pw-any") ? 0 : !strcmp(t, "pw-spnego") ? &spn2 : &krb, 1, &cred, 0, 0);
        printf("password %.0f ms; ", now() - t0);
        if (major >> 16) { printf("no credential"); why(major, minor, &KRB5); return 1; }
    }
    t0 = now();
    major = gss_init_sec_context(&minor, cred, &ctx, name, mech, 0, 0, cb, 0, 0, &out, &flags, 0);
    printf("init %.0f ms, ", now() - t0);
    if (major >> 16) { printf("error"); why(major, minor, mech); return 1; }
    printf("%lu bytes, %s", (unsigned long)out.length, major & 1 ? "more to come" : "complete");
    if (!gss_accept_sec_context) { printf("\n"); return 0; }
    lack = gss_accept_sec_context(&minor, &sctx, 0, &out, scb, &src, 0, &reply, 0, 0, 0);
    if (lack >> 16) { printf("; not accepted"); why(lack, minor, mech); return 1; }
    if (!(lack & 1) && src && !(gss_display_name(&m, src, &in, 0) >> 16)) printf("; accepted: %.*s", (int)in.length, (char *)in.value);
    printf("; reply %lu bytes", (unsigned long)reply.length);
    if (reply.length && (major & 1)) {
        Buf o2 = { 0, 0 };
        major = gss_init_sec_context(&minor, cred, &ctx, name, mech, 0, 0, cb, &reply, 0, &o2, &flags, 0);
        if (major >> 16) { printf("; its check fails"); why(major, minor, mech); return 1; }
        printf("; checked, %s, %lu bytes more", major & 1 ? "more to come" : "complete", (unsigned long)o2.length);
    }
    printf("\n");
    return 0;
}

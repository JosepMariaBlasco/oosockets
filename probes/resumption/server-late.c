/* R9, a server's sessions: can they wait for the checks after the handshake?
   gcc -w -o /tmp/server-late server-late.c -lssl -lcrypto
   /tmp/server-late ../../tests/certs/server.pem ../../tests/certs/client.pem
   Each line is one connection, the client's and the server's ends in this process.
   The server's "checks" are done here after both ends have finished. */
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/rand.h>
#include <openssl/evp.h>
#include <openssl/core_names.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <netinet/in.h>

enum { TICKETS, NOKEY, KEYS, STORE, RETRY, GENFAIL };
static const char *wayName[] = { "tickets as they are", "ticket key callback says 0", "a ticket key for each connection",
                                 "sessions kept by us", "verify callback asks to be retried", "ticket callback refuses" };
static int way, dtls, ver;

/* what the server keeps */
#define MAX 64
static struct { unsigned char name[16], key[64]; int good; } keys[MAX]; static int nKeys;
static struct { SSL_SESSION *ses; int good; } kept[MAX]; static int nKept;
static int storeRefuses;                         /* our get callback finds the certificate no longer good */

/* what one connection did */
static int verifies, retries, newCalls, getCalls, keyCalls, news, tickLen, finishedAtNew, finishedAtKey, ticketMsgs;
static SSL_SESSION *got;

static int verifyCb(X509_STORE_CTX *c, void *a)
{
    verifies++;
    if (way == RETRY && retries < 3)
    {
        SSL *s = X509_STORE_CTX_get_ex_data(c, SSL_get_ex_data_X509_STORE_CTX_idx());
        retries++;
        return SSL_set_retry_verify(s);
    }
    X509_STORE_CTX_set_error(c, X509_V_OK);
    return 1;
}
static int clientVerify(X509_STORE_CTX *c, void *a) { return 1; }
static int clientNew(SSL *s, SSL_SESSION *x) { news++; SSL_SESSION_free(got); got = SSL_SESSION_dup(x); return 0; }
static void clientMsg(int w, int v, int type, const void *b, size_t len, SSL *s, void *a)
{
    const unsigned char *p = b;
    if (!w && type == 22 && len > 4 && p[0] == 4)        /* NewSessionTicket */
    {
        ticketMsgs++;
        tickLen = (int)len;
    }
}
static int serverNew(SSL *s, SSL_SESSION *x)
{
    newCalls++; finishedAtNew = SSL_is_init_finished(s);
    if (nKept < MAX) { kept[nKept].ses = SSL_SESSION_dup(x); kept[nKept++].good = 0; }
    return 0;
}
static SSL_SESSION *serverGet(SSL *s, const unsigned char *id, int len, int *copy)
{
    getCalls++; *copy = 0;
    for (int i = 0; i < nKept; i++)
    {
        unsigned int l; const unsigned char *k = SSL_SESSION_get_id(kept[i].ses, &l);
        if ((int)l == len && memcmp(k, id, l) == 0 && kept[i].good && !storeRefuses) return SSL_SESSION_dup(kept[i].ses);
    }
    return NULL;
}
static int keyCb(SSL *s, unsigned char *name, unsigned char *iv, EVP_CIPHER_CTX *c, EVP_MAC_CTX *m, int enc)
{
    int i;
    keyCalls++; finishedAtKey = SSL_is_init_finished(s);
    if (enc)
    {
        if (way == NOKEY) return 0;
        i = nKeys++;
        RAND_bytes(keys[i].name, 16); RAND_bytes(keys[i].key, 64); keys[i].good = 0;
        memcpy(name, keys[i].name, 16); RAND_bytes(iv, 16);
    }
    else
    {
        for (i = 0; i < nKeys && memcmp(keys[i].name, name, 16); i++);
        if (i == nKeys || !keys[i].good) return 0;       /* a full handshake */
    }
    OSSL_PARAM p[] = { OSSL_PARAM_construct_octet_string(OSSL_MAC_PARAM_KEY, keys[i].key + 32, 32),
                       OSSL_PARAM_construct_utf8_string(OSSL_MAC_PARAM_DIGEST, "SHA256", 0), OSSL_PARAM_construct_end() };
    EVP_CipherInit_ex(c, EVP_aes_256_cbc(), NULL, keys[i].key, iv, enc);
    EVP_MAC_CTX_set_params(m, p);
    return 1;
}
static int genCb(SSL *s, void *a) { return 0; }
static SSL_TICKET_RETURN decCb(SSL *s, SSL_SESSION *x, const unsigned char *n, size_t l, SSL_TICKET_STATUS st, void *a)
{ return st == SSL_TICKET_SUCCESS ? SSL_TICKET_RETURN_USE : SSL_TICKET_RETURN_IGNORE; }

static int num(STACK_OF(X509) *x) { return x ? sk_X509_num(x) : -1; }

static SSL_CTX *server(const char *pem, const char *sid)
{
    SSL_CTX *c = SSL_CTX_new(dtls ? DTLS_server_method() : TLS_server_method());
    SSL_CTX_set_min_proto_version(c, ver); SSL_CTX_set_max_proto_version(c, ver);
    SSL_CTX_set_default_passwd_cb_userdata(c, "test");
    if (SSL_CTX_use_certificate_chain_file(c, pem) != 1 || SSL_CTX_use_PrivateKey_file(c, pem, 1) != 1) { ERR_print_errors_fp(stdout); _exit(1); }
    SSL_CTX_set_verify(c, SSL_VERIFY_PEER | SSL_VERIFY_FAIL_IF_NO_PEER_CERT, 0);
    SSL_CTX_set_cert_verify_callback(c, verifyCb, 0);
    SSL_CTX_set_session_id_context(c, (const unsigned char *)sid, strlen(sid));
    SSL_CTX_set_num_tickets(c, way == TICKETS ? 2 : 0);
    SSL_CTX_set_session_cache_mode(c, SSL_SESS_CACHE_OFF);
    if (way == STORE)
    {
        SSL_CTX_set_options(c, SSL_OP_NO_TICKET);
        SSL_CTX_set_session_cache_mode(c, SSL_SESS_CACHE_SERVER | SSL_SESS_CACHE_NO_INTERNAL);
        SSL_CTX_sess_set_new_cb(c, serverNew); SSL_CTX_sess_set_get_cb(c, serverGet);
    }
    if (way == NOKEY || way == KEYS) SSL_CTX_set_tlsext_ticket_key_evp_cb(c, keyCb);
    if (way == GENFAIL) SSL_CTX_set_session_ticket_cb(c, genCb, decCb, NULL);
    return c;
}

static void ends(SSL *c, SSL *s, int *fd)
{
    if (!dtls)
    {
        socketpair(AF_UNIX, SOCK_STREAM, 0, fd);
        SSL_set_fd(c, fd[0]); SSL_set_fd(s, fd[1]);
    }
    else
    {
        struct sockaddr_in a[2]; socklen_t l = sizeof a[0];
        for (int i = 0; i < 2; i++)
        {
            memset(&a[i], 0, sizeof a[i]); a[i].sin_family = AF_INET; a[i].sin_addr.s_addr = htonl(INADDR_LOOPBACK);
            fd[i] = socket(AF_INET, SOCK_DGRAM, 0); bind(fd[i], (void *)&a[i], l); getsockname(fd[i], (void *)&a[i], &l);
        }
        for (int i = 0; i < 2; i++)
        {
            connect(fd[i], (void *)&a[1 - i], l);
            BIO *b = BIO_new_dgram(fd[i], BIO_NOCLOSE); BIO_ctrl(b, BIO_CTRL_DGRAM_SET_CONNECTED, 0, &a[1 - i]);
            SSL_set_bio(i ? s : c, b, b);
        }
    }
    fcntl(fd[0], F_SETFL, O_NONBLOCK); fcntl(fd[1], F_SETFL, O_NONBLOCK);
}

/* one connection; good: the checks after the handshake pass */
static void run(SSL_CTX *cc, SSL_CTX *sc, SSL_SESSION *use, int good, const char *what)
{
    SSL *c = SSL_new(cc), *s = SSL_new(sc); int fd[2], rc = 0, rs = 0, late = -9, before, wants = 0; char b[8];
    ends(c, s, fd);
    if (use) { SSL_SESSION *d = SSL_SESSION_dup(use); SSL_set_session(c, d); SSL_SESSION_free(d); }
    SSL_set_connect_state(c); SSL_set_accept_state(s);
    verifies = retries = newCalls = getCalls = keyCalls = news = ticketMsgs = tickLen = 0; finishedAtNew = finishedAtKey = -1;
    SSL_SESSION_free(got); got = NULL;
    int k0 = nKeys, s0 = nKept;
    for (int i = 0; i < 30 && (rc != 1 || rs != 1); i++)
    {
        ERR_clear_error();
        if (rc != 1) rc = SSL_do_handshake(c);
        if (rs != 1) { rs = SSL_do_handshake(s); if (rs != 1) { int e = SSL_get_error(s, rs); if (e == SSL_ERROR_WANT_RETRY_VERIFY) wants++; if (e == SSL_ERROR_SSL) break; } }
    }
    SSL_read(c, b, 8);                             /* what came with the handshake */
    before = ticketMsgs;
    printf("  %-46s hs %d/%d reused %d verify %d", what, rc, rs, SSL_session_reused(s), verifies);
    if (way == RETRY) printf(" retry seen %d", wants);
    if (rs != 1) printf(" [%s]", ERR_reason_error_string(ERR_peek_last_error()));
    if (rc == 1 && rs == 1)
    {
        X509 *p = SSL_get1_peer_certificate(s);
        printf(" | server has: cert %s chain %d ems %d", p ? "yes" : "NO", num(SSL_get_peer_cert_chain(s)), (int)SSL_get_extms_support(s));
        X509_free(p);
        if (good)
        {
            for (int i = k0; i < nKeys; i++) keys[i].good = 1;
            for (int i = s0; i < nKept; i++) kept[i].good = 1;
            if (way != TICKETS)
            {
                int w;
                late = SSL_new_session_ticket(s);
                SSL_read(c, b, 8); w = ticketMsgs - before;      /* sent at once? */
                k0 = nKeys - 1; s0 = nKept; SSL_write(s, "x", 1);
                for (int i = s0; i < nKept; i++) kept[i].good = 1;
                for (int i = k0 < 0 ? 0 : k0; i < nKeys; i++) keys[i].good = 1;
                SSL_read(c, b, 8);
                printf(" | asked afterwards %d (at once %d, with first data %d)", late, w, ticketMsgs - before - w);
            }
        }
    }
    printf(" | ticket messages: with handshake %d (%d bytes), client's new sessions %d", before, before ? tickLen : 0, news);
    if (newCalls) printf(", new-session cb %d (finished %d)", newCalls, finishedAtNew);
    if (getCalls) printf(", get cb %d", getCalls);
    if (keyCalls) printf(", key cb %d (finished %d)", keyCalls, finishedAtKey);
    printf("\n");
    ERR_clear_error(); SSL_shutdown(s); SSL_shutdown(c); SSL_free(c); SSL_free(s); close(fd[0]); close(fd[1]);
}
static SSL_SESSION *take(void) { SSL_SESSION *x = got ? SSL_SESSION_dup(got) : NULL; return x; }

int main(int ac, char **av)
{
    setvbuf(stdout, 0, _IONBF, 0);
    printf("%s\n", OpenSSL_version(OPENSSL_VERSION));
    for (int v = 0; v < 3; v++)
    {
        dtls = v == 1; ver = v == 0 ? TLS1_2_VERSION : v == 1 ? DTLS1_2_VERSION : TLS1_3_VERSION;
        for (way = TICKETS; way <= GENFAIL; way++)
        {
            nKeys = nKept = 0; storeRefuses = 0;
            SSL_CTX *cc = SSL_CTX_new(dtls ? DTLS_client_method() : TLS_client_method());
            SSL_CTX_set_min_proto_version(cc, ver); SSL_CTX_set_max_proto_version(cc, ver);
            SSL_CTX_set_default_passwd_cb_userdata(cc, "test");
            SSL_CTX_use_certificate_chain_file(cc, av[2]); SSL_CTX_use_PrivateKey_file(cc, av[2], 1);
            SSL_CTX_set_verify(cc, SSL_VERIFY_PEER, 0); SSL_CTX_set_cert_verify_callback(cc, clientVerify, 0);
            SSL_CTX_set_session_cache_mode(cc, SSL_SESS_CACHE_CLIENT | SSL_SESS_CACHE_NO_INTERNAL);
            SSL_CTX_sess_set_new_cb(cc, clientNew); SSL_CTX_set_msg_callback(cc, clientMsg);
            SSL_CTX *a = server(av[1], "one"), *b = server(av[1], "one"), *d = server(av[1], "two");
            SSL_SESSION *x;
            printf("--- %s, %s\n", v == 0 ? "TLS 1.2" : v == 1 ? "DTLS 1.2" : "TLS 1.3", wayName[way]);
            run(cc, a, NULL, 0, "a client that the checks refuse"); x = take();
            if (x) run(cc, a, x, 0, "it comes back with its session"); else puts("  (it has no session)");
            SSL_SESSION_free(x);
            run(cc, a, NULL, 1, "a good client"); x = take();
            if (x)
            {
                run(cc, a, x, 1, "it comes back");
                run(cc, b, x, 1, "to another context, the same id context");
                run(cc, d, x, 1, "to another context, another id context");
                storeRefuses = 1;
                if (way == STORE) run(cc, a, x, 1, "when our store no longer takes it");
            }
            else puts("  (it has no session)");
            SSL_SESSION_free(x);
            SSL_CTX_free(cc); SSL_CTX_free(a); SSL_CTX_free(b); SSL_CTX_free(d);
        }
    }
    return 0;
}

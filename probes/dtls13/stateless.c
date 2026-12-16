/* DTLS 1.3: SSL_stateless() with a fresh SSL refuses the second ClientHello.
   cc stateless.c -lssl -lcrypto; needs cert.pem and key.pem. No network: two queues of datagrams. */
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#define MAXQ 64
typedef struct { unsigned char d[MAXQ][20000]; int n[MAXQ]; int head, tail; } Q;
typedef struct { Q *in, *out; } End;
static void push(Q *q, const void *d, int n){ memcpy(q->d[q->tail%MAXQ], d, n); q->n[q->tail%MAXQ]=n; q->tail++; }
static int w(BIO *b,const char*d,int n){ End*e=BIO_get_data(b); BIO_clear_retry_flags(b); if(e->out) push(e->out,d,n); return n; }
static int r(BIO *b,char*d,int n){ End*e=BIO_get_data(b); BIO_clear_retry_flags(b); if(!e->in||e->in->head==e->in->tail){BIO_set_retry_read(b);return -1;}
  int k=e->in->n[e->in->head%MAXQ]; if(k>n)k=n; memcpy(d,e->in->d[e->in->head%MAXQ],k); e->in->head++; return k; }
static long ctl(BIO*b,int c,long n,void*p){ switch(c){case BIO_CTRL_FLUSH:return 1; case BIO_CTRL_DGRAM_QUERY_MTU: case BIO_CTRL_DGRAM_GET_FALLBACK_MTU:return 1200;
  case BIO_CTRL_DGRAM_SET_MTU:return n; case BIO_CTRL_DGRAM_SET_PEER: case BIO_CTRL_DGRAM_SET_CONNECTED:return 1; } return 0; }
static int cr(BIO*b){BIO_set_init(b,1);return 1;}
static BIO_METHOD *M;
static SSL *mk(SSL_CTX*c,End*e){SSL*s=SSL_new(c);BIO*b=BIO_new(M);BIO_set_data(b,e);SSL_set_bio(s,b,b);return s;}
static int gen(SSL *s, unsigned char *c, size_t *n) { memcpy(c, "cookie", 6); *n = 6; return 1; }
static int ver(SSL *s, const unsigned char *c, size_t n) { return n == 6 && memcmp(c, "cookie", 6) == 0; }
int main(void) {
  printf("%s\n", OpenSSL_version(0));
  M = BIO_meth_new(BIO_get_new_index() | BIO_TYPE_SOURCE_SINK, "queue");
  BIO_meth_set_write(M, w); BIO_meth_set_read(M, r); BIO_meth_set_ctrl(M, ctl); BIO_meth_set_create(M, cr);
  SSL_CTX *sc = SSL_CTX_new(DTLS_server_method()), *cc = SSL_CTX_new(DTLS_client_method());
  SSL_CTX_set_min_proto_version(sc, DTLS1_3_VERSION); SSL_CTX_set_min_proto_version(cc, DTLS1_3_VERSION);
  SSL_CTX_use_certificate_chain_file(sc, "cert.pem"); SSL_CTX_use_PrivateKey_file(sc, "key.pem", SSL_FILETYPE_PEM);
  static Q q1, q2; End ce = { &q2, &q1 }, se = { &q1, &q2 };
  SSL_CTX_set_stateless_cookie_generate_cb(sc, gen); SSL_CTX_set_stateless_cookie_verify_cb(sc, ver);
  SSL *c = mk(cc, &ce); SSL_set_connect_state(c); SSL_do_handshake(c);           /* ClientHello */
  SSL *s = mk(sc, &se); printf("first ClientHello:  SSL_stateless = %d\n", SSL_stateless(s)); SSL_free(s);
  ERR_print_errors_fp(stdout);
  SSL_do_handshake(c);                                          /* HelloRetryRequest read, ClientHello with the cookie */
  s = mk(sc, &se); int rc = SSL_stateless(s); printf("second ClientHello: SSL_stateless = %d, SSL_get_error = %d\n", rc, SSL_get_error(s, rc));
  ERR_print_errors_fp(stdout);
  return 0;
}

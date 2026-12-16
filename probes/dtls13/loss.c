/* P24: the DTLS 1.3 cookie exchange of one SSL with SSL_OP_COOKIE_EXCHANGE,
   when something is lost, repeated or out of order.
   Two SSLs joined by queues of datagrams; no network. */
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/rand.h>
#include <malloc.h>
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
static int gens,vers;
static int gen(SSL*s,unsigned char*c,unsigned int*n){gens++;memcpy(c,"0123456789abcdef",16);*n=16;return 1;}
static int ver(SSL*s,const unsigned char*c,unsigned int n){vers++;return n==16&&!memcmp(c,"0123456789abcdef",16);}
static void show(const char*who,Q*q,int from){ for(int i=from;i<q->tail;i++){unsigned char*d=q->d[i%MAXQ]; printf("   %s %d bytes: rec type %d epoch %d seq %d",who,q->n[i%MAXQ],d[0],d[3]<<8|d[4],d[10]);
   if(d[0]==22&&!d[3]&&!d[4])printf(" hs type %d len %d mseq %d frag %d+%d",d[13],d[14]<<16|d[15]<<8|d[16],d[17]<<8|d[18],d[19]<<16|d[20]<<8|d[21],d[22]<<16|d[23]<<8|d[24]); puts("");}}
static void errs(const char*t){unsigned long e;while((e=ERR_get_error()))printf("   %s: %s\n",t,ERR_error_string(e,NULL));}
static int finish(SSL*c,SSL*s,Q*q1,Q*q2){ for(int i=0;i<12;i++){ SSL_do_handshake(c);errs("client");SSL_do_handshake(s);errs("server");
   if(SSL_is_init_finished(c)&&SSL_is_init_finished(s))break;}
   int ok=SSL_is_init_finished(c)&&SSL_is_init_finished(s); char b[100]; int n=0;
   if(ok){SSL_write(c,"hello",5);n=SSL_read(s,b,100); SSL_write(s,"world",5); n+=SSL_read(c,b,100);}
   printf("   => finished %d %s, data %d\n",ok,SSL_get_version(s),n); errs("end"); return ok&&n==10; }
#include <unistd.h>
static void retime(SSL*x,const char*t){struct timeval tv; int g=DTLSv1_get_timeout(x,&tv); printf("   %s timer: %d (%ld.%03ld)\n",t,g,(long)tv.tv_sec,(long)tv.tv_usec/1000);}
int main(void){
  printf("%s\n",OpenSSL_version(0)); M=BIO_meth_new(BIO_get_new_index()|BIO_TYPE_SOURCE_SINK,"q");BIO_meth_set_write(M,w);BIO_meth_set_read(M,r);BIO_meth_set_ctrl(M,ctl);BIO_meth_set_create(M,cr);
  const char*T[]={"HRR lost, client sends CH1 again","CH1 twice","CH1's fragments in the other order","CH1's second fragment lost, then both again","server's flight lost (its timer)","CH2 twice","CH2's fragments in the other order"};
  for(int g=0;g<2;g++)for(int t=0;t<7;t++){ if(!g&&(t==2||t==3||t==6))continue; printf("-- %s, %s\n",T[t],g?"default groups (two datagrams)":"X25519 (one datagram)"); gens=vers=0;
    SSL_CTX*sc=SSL_CTX_new(DTLS_server_method()),*cc=SSL_CTX_new(DTLS_client_method());
    SSL_CTX_set_min_proto_version(sc,DTLS1_2_VERSION); SSL_CTX_use_certificate_chain_file(sc,"cert.pem");SSL_CTX_use_PrivateKey_file(sc,"key.pem",1);
    SSL_CTX_set_num_tickets(sc,0); SSL_CTX_set_options(sc,SSL_OP_COOKIE_EXCHANGE|SSL_OP_NO_RENEGOTIATION);SSL_CTX_set_cookie_generate_cb(sc,gen);SSL_CTX_set_cookie_verify_cb(sc,ver);
    if(!g)SSL_CTX_set1_groups_list(cc,"X25519");
    static Q q1,q2; memset(&q1,0,sizeof q1);memset(&q2,0,sizeof q2); End ce={&q2,&q1},se={&q1,&q2}; SSL*c=mk(cc,&ce),*s=mk(sc,&se);SSL_set_connect_state(c);SSL_set_accept_state(s);
    SSL_do_handshake(c); int k=q1.tail;
    #define SWAP(a,b) {static unsigned char x[20000];memcpy(x,q1.d[a],20000);memcpy(q1.d[a],q1.d[b],20000);memcpy(q1.d[b],x,20000);int n=q1.n[a];q1.n[a]=q1.n[b];q1.n[b]=n;}
    if(t==1)for(int i=0;i<k;i++)push(&q1,q1.d[i],q1.n[i]);
    if(t==2)SWAP(0,1)
    if(t==3)q1.tail--;
    SSL_do_handshake(s);errs("server"); retime(s,"server");
    if(t==0||t==3){ if(t==0)q2.head=q2.tail; sleep(1);usleep(100000); DTLSv1_handle_timeout(c); int f=q2.tail; SSL_do_handshake(s);errs("server"); show("S>",&q2,f);}
    k=q1.tail; SSL_do_handshake(c);errs("client");
    if(t==5){int e=q1.tail;for(int i=k;i<e;i++)push(&q1,q1.d[i],q1.n[i]);}
    if(t==6)SWAP(k,k+1)
    if(t==4){ SSL_do_handshake(s); retime(s,"server"); q2.head=q2.tail; sleep(1);usleep(100000); DTLSv1_handle_timeout(s); }
    finish(c,s,&q1,&q2); printf("   cookies made %d, checked %d\n",gens,vers);
    SSL_free(c);SSL_free(s);SSL_CTX_free(sc);SSL_CTX_free(cc);ERR_clear_error(); }
}

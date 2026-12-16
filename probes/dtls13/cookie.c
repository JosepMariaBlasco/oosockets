/* P24: ways to make the DTLS 1.3 cookie exchange without SSL_new_listener.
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
/* CH2 as a CH1: message_seq 0, cookie (44) and pre_shared_key (41) renamed */
static int asFirst(unsigned char*d,int n){ d[17]=d[18]=0; int p=25+2+32; p+=1+d[p]; p+=1+d[p]; p+=2+(d[p]<<8|d[p+1]); p+=1+d[p]; int end=p+2+(d[p]<<8|d[p+1]); p+=2; int f=0;
   if(end>n)return 0; while(p+4<=end){int t=d[p]<<8|d[p+1]; if(t==44||t==41){d[p]=0xfa;d[p+1]=0xfa;f|=t==44;} p+=4+(d[p+2]<<8|d[p+3]);} return f; }
int main(int ac,char**av){
  printf("%s\n",OpenSSL_version(0)); M=BIO_meth_new(BIO_get_new_index()|BIO_TYPE_SOURCE_SINK,"q");BIO_meth_set_write(M,w);BIO_meth_set_read(M,r);BIO_meth_set_ctrl(M,ctl);BIO_meth_set_create(M,cr);
  struct{const char*name;int min,max;const char*groups;}C[]={{"client 1.2 only",DTLS1_2_VERSION,DTLS1_2_VERSION,0},{"client 1.2-1.3, default groups",DTLS1_2_VERSION,0,0},{"client 1.3, X25519",DTLS1_3_VERSION,0,"X25519"},{"client 1.3, X25519MLKEM768",DTLS1_3_VERSION,0,"X25519MLKEM768"},{"client 1.3, P-521 first (HRR for the group)",DTLS1_3_VERSION,0,"P-521:X25519"}};
  for(int way=0;way<3;way++){ printf("\n##### %s\n",way==0?"A: one SSL, SSL_OP_COOKIE_EXCHANGE, SSL_accept":way==1?"B: SSL_stateless, a fresh SSL for each ClientHello":"C: stateless: SSL_stateless answers CH1; a fresh SSL gets CH2 made a CH1 (its HRR thrown away), then CH2");
   for(int i=0;i<5;i++){ printf("-- %s\n",C[i].name); gens=vers=0;
    SSL_CTX*sc=SSL_CTX_new(DTLS_server_method()),*cc=SSL_CTX_new(DTLS_client_method()); 
    SSL_CTX_set_min_proto_version(sc,DTLS1_2_VERSION); SSL_CTX_use_certificate_chain_file(sc,"cert.pem");SSL_CTX_use_PrivateKey_file(sc,"key.pem",1);
    SSL_CTX_set_num_tickets(sc,0); SSL_CTX_set_options(sc,SSL_OP_COOKIE_EXCHANGE|SSL_OP_NO_RENEGOTIATION);
    SSL_CTX_set_cookie_generate_cb(sc,gen);SSL_CTX_set_cookie_verify_cb(sc,ver);
    if(i==4)SSL_CTX_set1_groups_list(sc,"X25519");
    SSL_CTX_set_min_proto_version(cc,C[i].min);if(C[i].max)SSL_CTX_set_max_proto_version(cc,C[i].max); if(C[i].groups)SSL_CTX_set1_groups_list(cc,C[i].groups);
    static Q q1,q2; memset(&q1,0,sizeof q1);memset(&q2,0,sizeof q2); End ce={&q2,&q1},se={&q1,&q2}; SSL*c=mk(cc,&ce); SSL*s=0;
    SSL_set_connect_state(c); SSL_do_handshake(c);errs("client"); show("C>",&q1,0); int f1=q1.tail;
    if(way==0){ struct mallinfo2 a=mallinfo2(); s=mk(sc,&se);SSL_set_accept_state(s); SSL_do_handshake(s); struct mallinfo2 b=mallinfo2(); errs("server"); show("S>",&q2,0); printf("   server's memory while it waits: %zu bytes; cookies made %d\n",b.uordblks-a.uordblks,gens);
       SSL_do_handshake(c);show("C>",&q1,f1); finish(c,s,&q1,&q2); printf("   cookies checked %d\n",vers); }
    else { s=mk(sc,&se);SSL_set_accept_state(s); int rc=SSL_stateless(s); printf("   SSL_stateless 1: %d\n",rc); errs("server"); show("S>",&q2,0); SSL_free(s); if(rc!=0){s=0;goto out;}
       if(q1.head!=q1.tail)puts("   (datagrams left)");
       SSL_do_handshake(c);errs("client"); show("C>",&q1,f1);
       if(way==1){ s=mk(sc,&se);SSL_set_accept_state(s); rc=SSL_stateless(s); printf("   SSL_stateless 2: %d\n",rc); errs("server"); finish(c,s,&q1,&q2);} 
       else { if(q1.tail-q1.head!=1){puts("   CH2 in several datagrams: not for this way");s=0;goto out;}
          static Q t; memset(&t,0,sizeof t); push(&t,q1.d[q1.head%MAXQ],q1.n[q1.head%MAXQ]); if(!asFirst(t.d[0],t.n[0]))puts("   no cookie found");
          End te={&t,NULL}; s=mk(sc,&te);SSL_set_accept_state(s); rc=SSL_accept(s); printf("   made a CH1: rc %d err %d\n",rc,SSL_get_error(s,rc)); errs("server"); te=se; finish(c,s,&q1,&q2);} }
    out: SSL_free(c);if(s)SSL_free(s);SSL_CTX_free(sc);SSL_CTX_free(cc);ERR_clear_error(); } }
}

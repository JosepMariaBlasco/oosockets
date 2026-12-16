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

#include <unistd.h>

static unsigned char msg[20000];
/* the handshake message of datagrams a..b-1 of q, whole, as one record */
static int whole(Q*q,int a,int b,unsigned char*o,int seq,int rec){ int len=0; for(int i=a;i<b;i++){unsigned char*d=q->d[i%MAXQ];int off=d[19]<<16|d[20]<<8|d[21],n=d[22]<<16|d[23]<<8|d[24];
   if(i==a||off==0)memcpy(o,d,25); memcpy(o+25+off,d+25,n); len=d[14]<<16|d[15]<<8|d[16];}
   o[10]=rec;o[11]=(len+12)>>8;o[12]=len+12;o[17]=0;o[18]=seq;o[19]=o[20]=o[21]=0;o[22]=len>>16;o[23]=len>>8;o[24]=len; return len+25;}
static int fin(SSL*c,SSL*s){ char b[100];int n=0; for(int i=0;i<8;i++){int r1=SSL_do_handshake(c),e1=SSL_get_error(c,r1);errs("client");int r2=SSL_do_handshake(s),e2=SSL_get_error(s,r2);errs("server"); if(getenv("V"))printf("   step %d client %d/%d %s server %d/%d %s\n",i,r1,e1,SSL_state_string_long(c),r2,e2,SSL_state_string_long(s)); if(r1==1&&r2==1)break;}
   int ok=SSL_is_init_finished(c)&&SSL_is_init_finished(s); if(ok){SSL_write(c,"hello",5);n=SSL_read(s,b,100);SSL_write(s,"world",5);n+=SSL_read(c,b,100);} printf("   => finished %d %s, data %d\n",ok,SSL_get_version(s),n); return ok; }
int main(void){ printf("%s\n",OpenSSL_version(0)); M=BIO_meth_new(BIO_get_new_index()|BIO_TYPE_SOURCE_SINK,"q");BIO_meth_set_write(M,w);BIO_meth_set_read(M,r);BIO_meth_set_ctrl(M,ctl);BIO_meth_set_create(M,cr);
 const char*G[]={0,"X25519","X25519MLKEM768","P-521:X25519"};
 for(int way=0;way<2;way++)for(int g=0;g<4;g++){ printf("-- %s, %s\n",way?"CH1 itself again":"CH1 made from CH2",G[g]?G[g]:"default groups"); gens=vers=0;
  SSL_CTX*sc=SSL_CTX_new(DTLS_server_method()),*cc=SSL_CTX_new(DTLS_client_method()); SSL_CTX_set_min_proto_version(sc,DTLS1_2_VERSION);SSL_CTX_use_certificate_chain_file(sc,"cert.pem");SSL_CTX_use_PrivateKey_file(sc,"key.pem",1);
  SSL_CTX_set_num_tickets(sc,0);SSL_CTX_set_options(sc,SSL_OP_COOKIE_EXCHANGE|SSL_OP_NO_RENEGOTIATION);SSL_CTX_set_cookie_generate_cb(sc,gen);SSL_CTX_set_cookie_verify_cb(sc,ver); if(g==3)SSL_CTX_set1_groups_list(sc,"X25519"); if(G[g])SSL_CTX_set1_groups_list(cc,G[g]);
  static Q q1,q2,t,out;memset(&q1,0,sizeof q1);memset(&q2,0,sizeof q2);memset(&t,0,sizeof t);memset(&out,0,sizeof out); End ce={&q2,&q1},e1={&q1,&q2}; SSL*c=mk(cc,&ce);SSL_set_connect_state(c); SSL_do_handshake(c);int k=q1.tail;
  static unsigned char first[20000];int fn=whole(&q1,0,k,first,0,0);
  SSL*s=mk(sc,&e1);SSL_set_accept_state(s);SSL_do_handshake(s);errs("hrr");SSL_free(s); q1.head=q1.tail; SSL_do_handshake(c);errs("client"); int k2=q1.tail;
  int n=whole(&q1,k,k2,msg,0,0); if(way==0){ if(!asFirst(msg,n))puts("   no cookie"); push(&t,msg,n);} else push(&t,first,fn);
  if(getenv("SLEEP"))sleep(2);
  End e2={&t,NULL}; s=mk(sc,&e2);SSL_set_accept_state(s); int rc=SSL_do_handshake(s); printf("   first: rc %d err %d, cookies made %d\n",rc,SSL_get_error(s,rc),gens); errs("first");
  e2.in=&q1;e2.out=&q2; fin(c,s); printf("   checked %d\n",vers); SSL_free(c);SSL_free(s);SSL_CTX_free(sc);SSL_CTX_free(cc);ERR_clear_error(); }}

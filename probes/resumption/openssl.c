/* What an OpenSSL client and server have of the peer on a resumed session.
   resume <server.pem chain+key> <root.pem> <client.pem> <staple.der> */
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/ocsp.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
static int cverify, sverify, cstatus, cstaplelen; static SSL_SESSION *got; static int news;
static unsigned char *staple; static long staplen;
static int cv(X509_STORE_CTX *c, void *a){cverify++;return X509_verify_cert(c);}
static int sv(X509_STORE_CTX *c, void *a){sverify++;return X509_verify_cert(c);}
static int st(SSL *s, void *a){unsigned char *p=NULL;cstatus++;cstaplelen=(int)SSL_get_tlsext_status_ocsp_resp(s,&p);return 1;}
static int sst(SSL *s, void *a){unsigned char *c=OPENSSL_memdup(staple,staplen);SSL_set_tlsext_status_ocsp_resp(s,c,staplen);return SSL_TLSEXT_ERR_OK;}
static int nw(SSL *s, SSL_SESSION *x){news++;if(got)SSL_SESSION_free(got);got=x;return 1;}
static int n(STACK_OF(X509)*x){return x?sk_X509_num(x):-1;}
static int run(SSL_CTX *cc, SSL_CTX *sc, SSL_SESSION *use, const char *name, const char *what){
  SSL *c=SSL_new(cc),*s=SSL_new(sc);BIO *a,*b;BIO_new_bio_pair(&a,0,&b,0);SSL_set_bio(c,a,a);SSL_set_bio(s,b,b);
  SSL_set1_host(c,name);SSL_set_tlsext_host_name(c,name);
  if(use)SSL_set_session(c,use);
  SSL_set_connect_state(c);SSL_set_accept_state(s);cverify=sverify=cstatus=0;cstaplelen=-9;news=0;
  int rc=0,rs=0;for(int i=0;i<20&&(rc!=1||rs!=1);i++){if(rc!=1)rc=SSL_do_handshake(c);if(rs!=1)rs=SSL_do_handshake(s);}
  char buf[8];SSL_write(s,"x",1);SSL_read(c,buf,8);
  X509 *p=SSL_get1_peer_certificate(c),*q=SSL_get1_peer_certificate(s);
  printf("%-34s hs=%d/%d reused=%d | client: verify calls %d, status calls %d (len %d), cert %s, sent chain %d, verified chain %d, result %ld, new sessions %d | server: verify calls %d, cert %s, chain %d, verified %d\n",
   what,rc,rs,SSL_session_reused(c),cverify,cstatus,cstaplelen,p?"yes":"NO",n(SSL_get_peer_cert_chain(c)),n(SSL_get0_verified_chain(c)),SSL_get_verify_result(c),news,sverify,q?"yes":"NO",n(SSL_get_peer_cert_chain(s)),n(SSL_get0_verified_chain(s)));
  if(rc!=1||rs!=1)ERR_print_errors_fp(stdout);
  ERR_clear_error();X509_free(p);X509_free(q);SSL_shutdown(c);SSL_shutdown(s);SSL_shutdown(c);SSL_free(c);SSL_free(s);return rc==1;}
int main(int ac,char**av){
  FILE*f=fopen(av[4],"rb");staple=malloc(100000);staplen=fread(staple,1,100000,f);fclose(f);
  printf("%s\n",OpenSSL_version(OPENSSL_VERSION));
  for(int v=0;v<2;v++)for(int stateful=0;stateful<2;stateful++){
    int ver=v?TLS1_3_VERSION:TLS1_2_VERSION;
    SSL_CTX *cc=SSL_CTX_new(TLS_client_method()),*sc=SSL_CTX_new(TLS_server_method());
    SSL_CTX_set_min_proto_version(cc,ver);SSL_CTX_set_max_proto_version(cc,ver);
    SSL_CTX_set_default_passwd_cb_userdata(sc,"test");SSL_CTX_set_default_passwd_cb_userdata(cc,"test");
    if(SSL_CTX_use_certificate_chain_file(sc,av[1])!=1||SSL_CTX_use_PrivateKey_file(sc,av[1],1)!=1){ERR_print_errors_fp(stdout);return 1;}
    if(SSL_CTX_use_certificate_chain_file(cc,av[3])!=1||SSL_CTX_use_PrivateKey_file(cc,av[3],1)!=1){ERR_print_errors_fp(stdout);return 1;}
    SSL_CTX_load_verify_locations(cc,av[2],0);SSL_CTX_load_verify_locations(sc,av[2],0);
    SSL_CTX_set_verify(cc,SSL_VERIFY_PEER,0);SSL_CTX_set_verify(sc,SSL_VERIFY_PEER|SSL_VERIFY_FAIL_IF_NO_PEER_CERT,0);
    SSL_CTX_set_cert_verify_callback(cc,cv,0);SSL_CTX_set_cert_verify_callback(sc,sv,0);
    SSL_CTX_set_session_id_context(sc,(unsigned char*)"o",1);if(stateful)SSL_CTX_set_options(sc,SSL_OP_NO_TICKET);
    SSL_CTX_set_tlsext_status_type(cc,TLSEXT_STATUSTYPE_ocsp);SSL_CTX_set_tlsext_status_cb(cc,st);SSL_CTX_set_tlsext_status_cb(sc,sst);
    SSL_CTX_set_session_cache_mode(cc,SSL_SESS_CACHE_CLIENT|SSL_SESS_CACHE_NO_INTERNAL);SSL_CTX_sess_set_new_cb(cc,nw);
    printf("--- TLS 1.%d, server %s\n",v+2,stateful?"keeps sessions":"tickets");
    run(cc,sc,0,"localhost","full");
    SSL_SESSION *one=got;got=NULL;if(!one){puts("no session");continue;}SSL_SESSION_up_ref(one);
    printf("   session: resumable %d, timeout %ld s, ticket lifetime hint %lu, peer cert %s\n",SSL_SESSION_is_resumable(one),SSL_SESSION_get_timeout(one),SSL_SESSION_get_ticket_lifetime_hint(one),SSL_SESSION_get0_peer(one)?"yes":"NO");
    run(cc,sc,one,"localhost","resumed");
    SSL_SESSION *two=got;got=NULL;
    if(two)run(cc,sc,two,"localhost","resumed again, from the resumed's");
    run(cc,sc,one,"localhost","the first session, used twice");
    run(cc,sc,one,"other.example","resumed for another name");
    int l=i2d_SSL_SESSION(one,NULL);unsigned char*d=malloc(l),*e=d;i2d_SSL_SESSION(one,&e);const unsigned char*r=d;
    SSL_SESSION*x=d2i_SSL_SESSION(NULL,&r,l);run(cc,sc,x,"localhost","resumed, session as bytes");
    /* a client context of its own, as ooSockets makes per connection */
    SSL_CTX *c2=SSL_CTX_new(TLS_client_method());SSL_CTX_set_max_proto_version(c2,ver);SSL_CTX_set_verify(c2,SSL_VERIFY_PEER,0);
    SSL_CTX_set_cert_verify_callback(c2,cv,0);run(c2,sc,one,"localhost","another context (trusts nothing)");
  }
  return 0;}

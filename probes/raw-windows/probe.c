/* Which packets a raw socket of UDP, TCP or ICMP gets on Windows, by what it
   is bound to: every address, 127.0.0.1, an interface's. IPv4 and IPv6. */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mstcpip.h>
#include <stdio.h>
#include <string.h>
static char lan4[64] = "", lan6[64] = "";
static int addr(const char *t, int port, struct sockaddr_storage *a)
{ struct addrinfo h, *r; char p[8]; int n; memset(&h,0,sizeof h); h.ai_flags = AI_NUMERICHOST; h.ai_socktype = SOCK_DGRAM; sprintf(p,"%d",port);
  if (getaddrinfo(t,p,&h,&r)) return 0; n=(int)r->ai_addrlen; memcpy(a,r->ai_addr,n); freeaddrinfo(r); return n; }
static void lan(void)
{ char h[256]; struct addrinfo q,*r,*i; gethostname(h,256); memset(&q,0,sizeof q); q.ai_socktype=SOCK_DGRAM; getaddrinfo(h,0,&q,&r);
  for(i=r;i;i=i->ai_next){ char t[64]; getnameinfo(i->ai_addr,(int)i->ai_addrlen,t,64,0,0,NI_NUMERICHOST); printf("address %s\n",t);
    if(i->ai_family==AF_INET&&!lan4[0])strcpy(lan4,t); if(i->ai_family==AF_INET6&&!lan6[0])strcpy(lan6,t);} }
static void one(int fam, int proto, const char *bindTo, const char *to, int rcvall)
{ SOCKET r=socket(fam,SOCK_RAW,proto), u, v; struct sockaddr_storage a; int n, got=0, i; u_long nb=1; DWORD on=1, b; char buf[2000];
  printf("proto %2d bound %-28s to %-28s%s: ", proto, bindTo, to, rcvall?" RCVALL":"");
  if(r==INVALID_SOCKET){printf("socket %d\n",WSAGetLastError());return;}
  n=addr(bindTo,0,&a); if(bind(r,(struct sockaddr*)&a,n)){printf("bind %d\n",WSAGetLastError());closesocket(r);return;}
  if(rcvall&&WSAIoctl(r,SIO_RCVALL,&on,sizeof on,0,0,&b,0,0)){printf("rcvall %d\n",WSAGetLastError());closesocket(r);return;}
  ioctlsocket(r,FIONBIO,&nb);
  if(proto==17){ for(i=0;i<2;i++){ /* with a receiver, and to a port nobody has */
      int port=33434; v=socket(fam,SOCK_DGRAM,0); u=socket(fam,SOCK_DGRAM,0);
      if(i==0){struct sockaddr_storage m;int ml=sizeof m;n=addr(to,0,&a);bind(v,(struct sockaddr*)&a,n);getsockname(v,(struct sockaddr*)&m,&ml);port=ntohs(((struct sockaddr_in*)&m)->sin_port);}
      n=addr(to,port,&a); sendto(u,"PROBEPROBE",10,0,(struct sockaddr*)&a,n); Sleep(300); got=0;
      while((n=recv(r,buf,sizeof buf,0))>0) if(n>=10&&!memcmp(buf+n-10,"PROBEPROBE",10))got++;
      printf("%s %d  ", i==0?"with a receiver":"port nobody has", got); closesocket(v); closesocket(u);} }
  else if(proto==6){ SOCKET l=socket(fam,SOCK_STREAM,0),c=socket(fam,SOCK_STREAM,0);struct sockaddr_storage m;int ml=sizeof m;
      n=addr(to,0,&a);bind(l,(struct sockaddr*)&a,n);listen(l,1);getsockname(l,(struct sockaddr*)&m,&ml);connect(c,(struct sockaddr*)&m,ml);send(c,"PROBEPROBE",10,0);Sleep(300);
      while((n=recv(r,buf,sizeof buf,0))>0)got++; printf("packets %d",got);closesocket(l);closesocket(c);}
  printf("\n"); closesocket(r); }
int main(void)
{ WSADATA w; int p; const char *b[4],*t[4]; int i,j; WSAStartup(0x202,&w); setvbuf(stdout,0,_IONBF,0); lan();
  for(p=17;p>=6;p-=11){
    b[0]="0.0.0.0";b[1]="127.0.0.1";b[2]=lan4; t[0]="127.0.0.1";t[1]=lan4;
    for(i=0;i<3;i++)for(j=0;j<2;j++) if(b[i][0]&&t[j][0]) one(AF_INET,p,b[i],t[j],0);
    b[0]="::";b[1]="::1";b[2]=lan6; t[0]="::1";t[1]=lan6;
    for(i=0;i<3;i++)for(j=0;j<2;j++) if(b[i][0]&&t[j][0]) one(AF_INET6,p,b[i],t[j],0);
  }
  return 0; }

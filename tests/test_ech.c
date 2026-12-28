#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
typedef struct Conn Conn;
typedef struct { const char* hostname; const char* alpn; const unsigned char* ca_der; size_t ca_der_len; const unsigned char* ca_pem; size_t ca_pem_len; long long now_unix; int timeout_ms; unsigned flags; } TlsOptions;
int if_tls_connect(const char*,int,const TlsOptions*,Conn**,char*,size_t);
int if_tls_server_accept_fd(int,const unsigned char*,size_t,const unsigned char*,const char*,const unsigned char*,size_t,const unsigned char*,const unsigned char*,size_t,unsigned,Conn**,char*,size_t);
long if_tls_read(Conn*,unsigned char*,size_t);
long if_tls_write(Conn*,const unsigned char*,size_t);
void if_tls_close(Conn*);
int if_tls_ech_accepted(const Conn*);
int if_tls_session_resumed(const Conn*);
const char* if_tls_peer_name(const Conn*);
int if_tls_set_ech_config(const char*,const unsigned char*,size_t);
void if_tls_clear_ech_configs(void);
void if_tls_clear_session_cache(void);
int if_x25519_base(const unsigned char*,unsigned char*);
static unsigned char cert[4096]; static size_t cert_len;
static unsigned char priv[32];
static unsigned char ech_priv1[32], ech_priv2[32];
static unsigned char ech_cfg1[512], ech_cfg2[512]; static size_t ech_cfg1_len, ech_cfg2_len;
static int failures=0;
#define CHECK(cond,msg) do{ if(!(cond)){ printf("FAIL %s\n",msg); failures++; } else printf("ok %s\n",msg); }while(0)
static size_t build_ech(unsigned char* out,int id,const unsigned char* privkey){
 unsigned char pk[32]; if_x25519_base(privkey,pk);
 const char* pub="public.example"; size_t pub_len=strlen(pub);
 size_t cfg_len=1+2+2+32+2+4+1+1+pub_len+2;
 size_t pos=0; out[pos++]=(2+2+cfg_len)>>8; out[pos++]=(2+2+cfg_len)&255;
 out[pos++]=0xfe; out[pos++]=0x0d; out[pos++]=cfg_len>>8; out[pos++]=cfg_len&255;
 out[pos++]=id; out[pos++]=0; out[pos++]=0x20; out[pos++]=0; out[pos++]=32;
 memcpy(out+pos,pk,32); pos+=32;
 out[pos++]=0; out[pos++]=4; out[pos++]=0; out[pos++]=1; out[pos++]=0; out[pos++]=1;
 out[pos++]=0; out[pos++]=pub_len; memcpy(out+pos,pub,pub_len); pos+=pub_len;
 out[pos++]=0; out[pos++]=0; return pos;
}
typedef struct { int listen_fd; int mode; int accepts; int ech_states[4]; int resumed[4]; char peer[4][256]; } ServerCtx;
static void* server_thread(void* arg){
 ServerCtx* ctx=arg;
 for(int i=0;i<ctx->accepts;i++){
  int fd=accept(ctx->listen_fd,NULL,NULL); if(fd<0) return NULL;
  Conn* conn=NULL; char err[256]={0};
  const unsigned char* cfg=ech_cfg1; size_t cfg_len=ech_cfg1_len; const unsigned char* epriv=ech_priv1;
  const unsigned char* retry=NULL; size_t retry_len=0; unsigned flags=0;
  if(ctx->mode==1) flags=1;
  if(ctx->mode==2 && i==0){ flags=2; retry=ech_cfg2; retry_len=ech_cfg2_len; }
  if(ctx->mode==2 && i==1){ cfg=ech_cfg2; cfg_len=ech_cfg2_len; epriv=ech_priv2; }
  if(ctx->mode==3 && i==0){ flags=2; }
  int rc=if_tls_server_accept_fd(fd,cert,cert_len,priv,"http/1.1",cfg,cfg_len,epriv,retry,retry_len,flags,&conn,err,sizeof err);
  if(rc!=0){ printf("server accept rc=%d err=%s\n",rc,err); ctx->ech_states[i]=-99; close(fd); continue; }
  ctx->ech_states[i]=if_tls_ech_accepted(conn);
  ctx->resumed[i]=if_tls_session_resumed(conn);
  const char* pn=if_tls_peer_name(conn); if(pn) strncpy(ctx->peer[i],pn,255);
  unsigned char buf[1024]; long n=if_tls_read(conn,buf,sizeof buf);
  if(n>0) if_tls_write(conn,buf,n);
  if_tls_close(conn);
 }
 return NULL;
}
static int run_client(ServerCtx* ctx,int mode,int accepts,Conn** out_conn){
 int lfd=socket(AF_INET,SOCK_STREAM,0); int one=1; setsockopt(lfd,SOL_SOCKET,SO_REUSEADDR,&one,sizeof one);
 struct sockaddr_in addr={0}; addr.sin_family=AF_INET; addr.sin_addr.s_addr=htonl(0x7f000001); addr.sin_port=0;
 bind(lfd,(struct sockaddr*)&addr,sizeof addr); listen(lfd,4);
 socklen_t alen=sizeof addr; getsockname(lfd,(struct sockaddr*)&addr,&alen);
 memset(ctx,0,sizeof *ctx); ctx->listen_fd=lfd; ctx->mode=mode; ctx->accepts=accepts;
 pthread_t th; pthread_create(&th,NULL,server_thread,ctx);
 TlsOptions opts={0}; opts.hostname="secret.example"; opts.alpn="http/1.1"; opts.ca_der=cert; opts.ca_der_len=cert_len; opts.timeout_ms=5000;
 char err[256]={0}; Conn* conn=NULL;
 int rc=if_tls_connect("127.0.0.1",ntohs(addr.sin_port),&opts,&conn,err,sizeof err);
 if(rc!=0) printf("client rc=%d err=%s\n",rc,err);
 *out_conn=conn;
 if(conn){
   const char* msg="hello-ech"; if_tls_write(conn,(const unsigned char*)msg,strlen(msg));
   unsigned char buf[1024]; long n=if_tls_read(conn,buf,sizeof buf);
   CHECK(n==(long)strlen(msg)&&memcmp(buf,msg,n)==0,"echo");
 }
 pthread_join(th,NULL); close(lfd);
 return rc;
}
int main(int argc,char**argv){ int only=argc>1?atoi(argv[1]):0;
 FILE* f=fopen("cert.der","rb"); if(!f){ printf("FAIL cert.der missing\n"); return 1; } cert_len=fread(cert,1,sizeof cert,f); fclose(f);
 unsigned char keyder[256]; f=fopen("key.der","rb"); if(!f){ printf("FAIL key.der missing\n"); return 1; } size_t klen=fread(keyder,1,sizeof keyder,f); fclose(f); if(cert_len==0||klen<39){ printf("FAIL cert/key too short\n"); return 1; }
 memcpy(priv,keyder+7,32);
 for(int i=0;i<32;i++){ ech_priv1[i]=i+1; ech_priv2[i]=100+i; }
 ech_cfg1_len=build_ech(ech_cfg1,7,ech_priv1);
 ech_cfg2_len=build_ech(ech_cfg2,8,ech_priv2);
 Conn* conn=NULL; ServerCtx ctx;
 if_tls_clear_ech_configs(); if_tls_clear_session_cache();
 CHECK(if_tls_set_ech_config("secret.example",ech_cfg1,ech_cfg1_len)==0,"set ech");
 if(only==0||only==1){ CHECK(run_client(&ctx,0,1,&conn)==0,"ech accepted connect");
 CHECK(ctx.ech_states[0]==1,"server ech accepted");
 CHECK(strcmp(ctx.peer[0],"secret.example")==0,"server sni secret");
 if(conn) if_tls_close(conn); }
 if(only==0||only==2){ CHECK(run_client(&ctx,1,1,&conn)==0,"ech hrr connect");
 CHECK(ctx.ech_states[0]==1,"server ech hrr accepted");
 if(conn) if_tls_close(conn); }
 if(only==0||only==3){ CHECK(run_client(&ctx,2,2,&conn)==0,"ech retry connect");
 CHECK(ctx.ech_states[0]==2,"server first rejected");
 CHECK(ctx.ech_states[1]==1,"server retry accepted");
 if(conn) if_tls_close(conn); }
 if(only==0||only==4){ if_tls_clear_ech_configs(); if_tls_set_ech_config("secret.example",ech_cfg1,ech_cfg1_len);
 CHECK(run_client(&ctx,3,2,&conn)==0,"ech rejected no-retry connect");
 CHECK(ctx.ech_states[0]==2,"server rejected");
 CHECK(ctx.ech_states[1]==0,"server plain retry");
 if(conn) if_tls_close(conn); }
 if(only==0||only==5){ if_tls_clear_ech_configs(); if_tls_clear_session_cache();
 if_tls_set_ech_config("secret.example",ech_cfg1,ech_cfg1_len);
 CHECK(run_client(&ctx,0,1,&conn)==0,"resumption first");
 if(conn) if_tls_close(conn);
 CHECK(run_client(&ctx,0,1,&conn)==0,"resumption second ech");
 CHECK(ctx.ech_states[0]==1,"resumption ech accepted");
 printf("server resumed=%d peer=%s\n",ctx.resumed[0],ctx.peer[0]);
 if(conn) if_tls_close(conn); }
 printf("failures=%d\n",failures); return failures?1:0;
}

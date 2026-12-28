import ctypes, sys, time
import os, subprocess, tempfile
lib=ctypes.CDLL(os.environ.get("IF_LIB","libillca.so"))
class TlsOptions(ctypes.Structure):
    _fields_=[("hostname",ctypes.c_char_p),("alpn",ctypes.c_char_p),("ca_der",ctypes.c_char_p),("ca_der_len",ctypes.c_size_t),("ca_pem",ctypes.c_char_p),("ca_pem_len",ctypes.c_size_t),("now_unix",ctypes.c_int64),("timeout_ms",ctypes.c_int),("flags",ctypes.c_uint32)]
class Header(ctypes.Structure):
    _fields_=[("name",ctypes.c_char_p),("value",ctypes.c_char_p),("never_index",ctypes.c_bool)]
class OwnedHeader(ctypes.Structure):
    _fields_=[("name",ctypes.c_char_p),("value",ctypes.c_char_p)]
for name,restype,argtypes in [
 ("if_quic_conn_client_new",ctypes.c_void_p,[ctypes.c_char_p,ctypes.c_char_p,ctypes.POINTER(TlsOptions)]),
 ("if_quic_conn_server_new",ctypes.c_void_p,[ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p,ctypes.c_char_p,ctypes.c_uint32]),
 ("if_quic_conn_poll",ctypes.c_int,[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_size_t),ctypes.c_uint64]),
 ("if_quic_conn_feed",ctypes.c_int,[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_uint64]),
 ("if_quic_conn_handshake_done",ctypes.c_bool,[ctypes.c_void_p]),
 ("if_h3_session_new",ctypes.c_void_p,[ctypes.c_void_p]),
 ("if_h3_session_process",ctypes.c_int,[ctypes.c_void_p]),
 ("if_h3_client_request",ctypes.c_int,[ctypes.c_void_p,ctypes.POINTER(Header),ctypes.c_size_t,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_uint64)]),
 ("if_h3_server_next_request",ctypes.c_int,[ctypes.c_void_p,ctypes.POINTER(ctypes.c_uint64),ctypes.POINTER(ctypes.POINTER(OwnedHeader)),ctypes.POINTER(ctypes.c_size_t),ctypes.POINTER(ctypes.c_char_p),ctypes.POINTER(ctypes.c_size_t)]),
 ("if_h3_server_respond",ctypes.c_int,[ctypes.c_void_p,ctypes.c_uint64,ctypes.POINTER(Header),ctypes.c_size_t,ctypes.c_char_p,ctypes.c_size_t]),
 ("if_h3_stream_result",ctypes.c_int,[ctypes.c_void_p,ctypes.c_uint64,ctypes.POINTER(ctypes.POINTER(OwnedHeader)),ctypes.POINTER(ctypes.c_size_t),ctypes.POINTER(ctypes.c_char_p),ctypes.POINTER(ctypes.c_size_t)]),
 ("if_h3_peer_settings_received",ctypes.c_bool,[ctypes.c_void_p]),
 ("if_quic_conn_key_update",ctypes.c_int,[ctypes.c_void_p]),
 ("if_quic_conn_ping",None,[ctypes.c_void_p]),
 ("if_quic_conn_send_datagram",ctypes.c_int,[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t]),
 ("if_quic_conn_recv_datagram",ctypes.c_int,[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.POINTER(ctypes.c_size_t)]),
 ("if_quic_conn_close",None,[ctypes.c_void_p,ctypes.c_uint64,ctypes.c_char_p]),
 ("if_quic_conn_closed",ctypes.c_bool,[ctypes.c_void_p]),
]:
    f=getattr(lib,name); f.restype=restype; f.argtypes=argtypes
_tmp=tempfile.mkdtemp()
subprocess.run(["openssl","req","-x509","-newkey","ec","-pkeyopt","ec_paramgen_curve:P-256","-keyout",_tmp+"/key.pem","-out",_tmp+"/cert.pem","-days","3650","-nodes","-subj","/CN=secret.example","-addext","subjectAltName=DNS:secret.example,DNS:public.example,DNS:localhost"],check=True,capture_output=True)
subprocess.run(["openssl","x509","-in",_tmp+"/cert.pem","-outform","DER","-out",_tmp+"/cert.der"],check=True,capture_output=True)
subprocess.run(["openssl","ec","-in",_tmp+"/key.pem","-outform","DER","-out",_tmp+"/key.der"],check=True,capture_output=True)
cert=open(_tmp+"/cert.der","rb").read()
key=open(_tmp+"/key.der","rb").read()[7:39]
def scenario(name,server_flags,lossy=False):
    opts=TlsOptions(b"secret.example",b"h3",cert,len(cert),None,0,0,5000,0)
    client=lib.if_quic_conn_client_new(b"secret.example",b"h3",ctypes.byref(opts))
    server=lib.if_quic_conn_server_new(cert,len(cert),key,b"h3",server_flags)
    assert client and server, name
    ch3=lib.if_h3_session_new(client); sh3=lib.if_h3_session_new(server)
    assert ch3 and sh3
    headers=(Header*6)(Header(b":method",b"GET",False),Header(b":scheme",b"https",False),Header(b":authority",b"secret.example",False),Header(b":path",b"/hello?x=1",False),Header(b"accept-encoding",b"gzip, deflate, br, zstd",False),Header(b"user-agent",b"Illca",False))
    stream_id=ctypes.c_uint64(0)
    rc=lib.if_h3_client_request(ch3,headers,6,None,0,ctypes.byref(stream_id))
    assert rc==0,(name,"request",rc)
    queue=[]; counter=[0]; responded=[False]; result=[None]
    def poll(conn,dest):
        buf=ctypes.create_string_buffer(4096); out=ctypes.c_size_t(0)
        rc=lib.if_quic_conn_poll(conn,buf,4096,ctypes.byref(out),0)
        if rc==1:
            data=buf.raw[:out.value]; counter[0]+=1
            if lossy and counter[0]%7==3:
                return True
            queue.append((dest,data))
            if lossy and counter[0]%5==2:
                queue.append((dest,data))
            return True
        return False
    start=time.time()
    while time.time()-start<10:
        progress=False
        while poll(client,server): progress=True
        while poll(server,client): progress=True
        if lossy and len(queue)>=2:
            queue[0],queue[1]=queue[1],queue[0]
        while queue:
            dest,data=queue.pop(0); progress=True
            rc=lib.if_quic_conn_feed(dest,data,len(data),0)
            assert rc==0,(name,"feed","server" if dest==server else "client",rc,len(data),data[:16].hex())
        lib.if_h3_session_process(ch3); lib.if_h3_session_process(sh3)
        if not responded[0]:
            sid=ctypes.c_uint64(0); hdrs=ctypes.POINTER(OwnedHeader)(); count=ctypes.c_size_t(0); body=ctypes.c_char_p(); blen=ctypes.c_size_t(0)
            rc=lib.if_h3_server_next_request(sh3,ctypes.byref(sid),ctypes.byref(hdrs),ctypes.byref(count),ctypes.byref(body),ctypes.byref(blen))
            if rc==0:
                got={hdrs[i].name:hdrs[i].value for i in range(count.value)}
                assert got.get(b":path")==b"/hello?x=1",(name,got)
                assert got.get(b"accept-encoding")==b"gzip, deflate, br, zstd",got
                resp=(Header*3)(Header(b":status",b"200",False),Header(b"content-type",b"text/plain",False),Header(b"x-illca",b"h3-ok",False))
                payload=b"hello-http3-"*200
                rc=lib.if_h3_server_respond(sh3,sid.value,resp,3,payload,len(payload))
                assert rc==0,(name,"respond",rc)
                responded[0]=True; progress=True
        hdrs=ctypes.POINTER(OwnedHeader)(); count=ctypes.c_size_t(0); body=ctypes.c_char_p(); blen=ctypes.c_size_t(0)
        rc=lib.if_h3_stream_result(ch3,stream_id.value,ctypes.byref(hdrs),ctypes.byref(count),ctypes.byref(body),ctypes.byref(blen))
        if rc==0:
            got={hdrs[i].name:hdrs[i].value for i in range(count.value)}
            data=ctypes.string_at(body.value,blen.value) if blen.value else b""
            result[0]=(got,data)
            break
        if not progress:
            time.sleep(0.05)
    assert result[0],(name,"no response","hs",lib.if_quic_conn_handshake_done(client),lib.if_quic_conn_handshake_done(server),"responded",responded[0])
    got,data=result[0]
    assert got.get(b":status")==b"200",got
    assert data==b"hello-http3-"*200,len(data)
    assert lib.if_h3_peer_settings_received(ch3)
    assert lib.if_h3_peer_settings_received(sh3)
    print(name,"ok datagrams",counter[0],"body",len(data))
    return client,server,ch3,sh3
scenario("basic",0)
scenario("retry+hrr",3)
c,s,ch,sh=scenario("lossy",0,lossy=True)
assert lib.if_quic_conn_key_update(c)==0
lib.if_quic_conn_ping(c)
assert lib.if_quic_conn_send_datagram(c,b"dg-hello",8)==0
for _ in range(50):
    for src,dst in [(c,s),(s,c)]:
        buf=ctypes.create_string_buffer(4096); out=ctypes.c_size_t(0)
        while lib.if_quic_conn_poll(src,buf,4096,ctypes.byref(out),0)==1:
            assert lib.if_quic_conn_feed(dst,buf.raw[:out.value],out.value,0)==0
buf=ctypes.create_string_buffer(64); out=ctypes.c_size_t(0)
rc=lib.if_quic_conn_recv_datagram(s,buf,64,ctypes.byref(out))
assert rc==1 and buf.raw[:out.value]==b"dg-hello",(rc,out.value)
print("key-update+datagram ok")
lib.if_quic_conn_close(c,0,b"done")
for _ in range(10):
    buf=ctypes.create_string_buffer(4096); out=ctypes.c_size_t(0)
    if lib.if_quic_conn_poll(c,buf,4096,ctypes.byref(out),0)==1:
        assert lib.if_quic_conn_feed(s,buf.raw[:out.value],out.value,0)==0
assert lib.if_quic_conn_closed(s)
print("close ok")
print("ALL OK")

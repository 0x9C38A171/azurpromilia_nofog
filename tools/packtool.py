# -*- coding: utf-8 -*-
# packtool.py v2 — 预计算“改动段密文”补丁包(NFP1) 并应用(仅 seek-write，无需解密)
# 新头: 'NFP1'(4) + u32 count + u64 orig_size + u32 orig_crc32 + u32 fmtver(=2) = 24B
# 记录: count × (u64 off + u32 size + bytes[size])
import struct, sys, zlib, os
FMT=2

def walk(d):
    segs=[]; p=0; n=len(d)
    while p+32<=n and d[p:p+8]==b'UnityFS\0':
        q=p+12; q=d.index(b'\0',q)+1; q=d.index(b'\0',q)+1
        s=struct.unpack_from('>q',d,q)[0]
        if s<=0 or p+s>n: break
        segs.append((p,s)); p+=s
    return segs

def build_pack(orig, patched):
    so=walk(orig); sp=walk(patched)
    assert len(so)==len(sp), (len(so),len(sp))
    recs=[]
    for a,b in zip(so,sp):
        assert a[1]==b[1]
        if orig[a[0]:a[0]+a[1]] != patched[b[0]:b[0]+b[1]]:
            recs.append((a[0],a[1],patched[b[0]:b[0]+b[1]]))
    out=bytearray(); out+=b'NFP1'; out+=struct.pack('<I',len(recs))
    out+=struct.pack('<Q',len(orig)); out+=struct.pack('<I',zlib.crc32(orig)&0xffffffff)
    out+=struct.pack('<I',FMT)
    for off,size,data in recs:
        out+=struct.pack('<QI',off,size); out+=data
    return bytes(out), recs

def apply_pack(orig, pack):
    # returns (out_bytes, status) status: 0 ok, 1 magic, 2 version-mismatch
    if pack[:4]!=b'NFP1': return None,1
    cnt=struct.unpack_from('<I',pack,4)[0]
    osz=struct.unpack_from('<Q',pack,8)[0]
    ocrc=struct.unpack_from('<I',pack,16)[0]
    fmt=struct.unpack_from('<I',pack,20)[0]
    if fmt!=FMT or osz!=len(orig) or ocrc!=(zlib.crc32(orig)&0xffffffff): return None,2
    p=24; out=bytearray(orig)
    for _ in range(cnt):
        off,size=struct.unpack_from('<QI',pack,p); p+=12
        out[off:off+size]=pack[p:p+size]; p+=size
    return bytes(out),0

if __name__=="__main__":
    orig=open(sys.argv[1],'rb').read(); patched=open(sys.argv[2],'rb').read(); outp=sys.argv[3]
    pack,recs=build_pack(orig,patched); open(outp,'wb').write(pack)
    rec,st=apply_pack(orig,pack)
    ok=(rec==patched)
    print("file=%s segs=%d changed=%d packKB=%.1f origKB=%.1f match=%s status=%d size_ok=%s crc_ok=%s"%(
        os.path.basename(sys.argv[1]),len(walk(orig)),len(recs),len(pack)/1024,len(orig)/1024, ok, st,
        rec is not None and len(rec)==len(orig), rec is not None and zlib.crc32(rec)==zlib.crc32(orig)))

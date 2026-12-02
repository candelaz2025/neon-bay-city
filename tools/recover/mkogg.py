import struct, sys, glob, os
def crc_table():
    t=[]
    for i in range(256):
        r=i<<24
        for _ in range(8):
            r=((r<<1)^0x04c11db7) if r&0x80000000 else (r<<1)
            r&=0xffffffff
        t.append(r)
    return t
T=crc_table()
def crc(d):
    c=0
    for b in d: c=((c<<8)&0xffffffff)^T[((c>>24)^b)&0xff]
    return c
def page(packets, gran, seq, flags, serial=0x4E42):
    lace=[]; body=b''
    for p in packets:
        n=len(p)
        while n>=255: lace.append(255); n-=255
        lace.append(n); body+=p
    assert len(lace)<=255
    hdr=struct.pack('<4sBBqIIIB',b'OggS',0,flags,gran,serial,seq,0,len(lace))+bytes(lace)
    pg=hdr+body
    c=crc(pg)
    return pg[:22]+struct.pack('<I',c)+pg[26:]
for f in glob.glob(sys.argv[1]+'/*.ogg.packets'):
    d=open(f,'rb').read(); o=0
    np_,=struct.unpack_from('<I',d,o); o+=4
    pages=[]
    for _ in range(np_):
        g,n=struct.unpack_from('<qI',d,o); o+=12
        pk=[]
        for _ in range(n):
            l,=struct.unpack_from('<I',d,o); o+=4; pk.append(d[o:o+l]); o+=l
        pages.append((g,pk))
    allp=[(g,p) for g,pk in pages for p in pk]
    assert allp[0][1][:7]==b'\x01vorbis', allp[0][1][:7]
    out=[]; seq=0
    out.append(page([allp[0][1]],0,seq,2)); seq+=1
    out.append(page([allp[1][1],allp[2][1]],0,seq,0)); seq+=1
    # audio: group by original page, splitting if >255 lacing values
    rest=[]
    k=3
    for g,pk in pages:
        for p in pk:
            pass
    idx=0
    for g,pk in pages:
        cur=[]
        for p in pk:
            if idx<3: idx+=1; continue
            idx+=1
            cur.append(p)
        if cur: rest.append((g,cur))
    for i,(g,pk) in enumerate(rest):
        last=i==len(rest)-1
        # split if needed
        chunk=[];lc=0
        for p in pk:
            need=len(p)//255+1
            if lc+need>255:
                out.append(page(chunk,-1,seq,0)); seq+=1; chunk=[];lc=0
            chunk.append(p); lc+=need
        out.append(page(chunk,g,seq,4 if last else 0)); seq+=1
    dst=f[:-len('.packets')]
    open(dst,'wb').write(b''.join(out)); os.remove(f)
    print(dst, os.path.getsize(dst), len(pages))

import struct,sys
sys.path.insert(0,'.')
d=open(sys.argv[1],'rb').read()
assert d[:4]==b'ECFG'
n,=struct.unpack_from('<I',d,4); o=8
def u32(o): return struct.unpack_from('<I',d,o)[0]
def s_(o):
    l=u32(o); return d[o+4:o+4+l].decode(), 4+l+((4-l%4)%4)
def esc(s): return '"'+s.replace('\\','\\\\').replace('"','\\"')+'"'
def var(o):
    h=u32(o); t=h&0xff; f64=h&(1<<16); p=o+4
    if t==0: return 'null',4
    if t==1: return ('true' if u32(p) else 'false'),8
    if t==2: return (str(struct.unpack_from('<q',d,p)[0]),12) if f64 else (str(struct.unpack_from('<i',d,p)[0]),8)
    if t==3: 
        v=struct.unpack_from('<d',d,p)[0] if f64 else struct.unpack_from('<f',d,p)[0]
        return repr(float(v)),(12 if f64 else 8)
    if t in (4,21):
        s,l=s_(p); return (esc(s) if t==4 else '&'+esc(s)),4+l
    if t==20:
        c=struct.unpack_from('<4f',d,p); return 'Color(%s)'%', '.join(repr(x) for x in c),20
    if t==27:
        cnt=u32(p)&0x7fffffff; q=p+4; items=[]
        for _ in range(cnt):
            k,l=var(q); q+=l; v,l=var(q); q+=l; items.append('%s: %s'%(k,v))
        return '{\n'+',\n'.join(items)+'\n}', q-o
    if t==28:
        cnt=u32(p)&0x7fffffff; q=p+4; items=[]
        for _ in range(cnt):
            v,l=var(q); q+=l; items.append(v)
        return '['+', '.join(items)+']', q-o
    if t==34:
        cnt=u32(p); q=p+4; items=[]
        for _ in range(cnt):
            s,l=s_(q); q+=l; items.append(esc(s))
        return 'PackedStringArray('+', '.join(items)+')', q-o
    raise Exception('type %d'%t)
sec={}
for _ in range(n):
    kl=u32(o); key=d[o+4:o+4+kl].decode(); o+=4+kl
    vl=u32(o); o+=4
    v,_l=var(o); o+=vl
    if '/' in key:
        s,k=key.split('/',1)
    else: s,k='',key
    sec.setdefault(s,[]).append((k,v))
out=['config_version=5','']
for s in sec:
    if s: out.append('[%s]'%s); out.append('')
    for k,v in sec[s]: out.append('%s=%s'%(k,v))
    out.append('')
print('\n'.join(out))

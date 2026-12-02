import struct, sys, os
pck, outdir = sys.argv[1], sys.argv[2]
f = open(pck, 'rb')
magic, ver, ma, mi, pa, flags = struct.unpack('<4sIIIII', f.read(0x18))
base, = struct.unpack('<Q', f.read(8)); f.read(64)
n, = struct.unpack('<I', f.read(4))
entries = []
for i in range(n):
    l, = struct.unpack('<I', f.read(4)); p = f.read(l).rstrip(b'\0').decode()
    off, sz = struct.unpack('<QQ', f.read(16)); f.read(16); fl, = struct.unpack('<I', f.read(4))
    entries.append((p, off + base, sz))
for p, off, sz in entries:
    dst = os.path.join(outdir, p)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    f.seek(off)
    open(dst, 'wb').write(f.read(sz))
print('extracted', len(entries))

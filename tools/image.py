import sys,struct,hashlib
CONFIG=(0,0x20000); VAULT=(0x9e0000,0xa00000); MEMORY=(0xab1000,0xab5000)
REGIONS=((0x8e0000,0x8e1000),(0xa00000,0xa21000),(0xae0000,0xe00000),(0xef8000,0xf0a000))
def read(p):
    d=open(p,'rb').read()
    if len(d)!=1<<24: raise SystemExit(p+': wrong size, expected 16 MiB')
    return d
def inside(i,r): return any(a<=i<b for a,b in r)
def check(chip,new,published):
    if chip[40:44]!=b'_FVH': raise SystemExit('unknown settings area; this BIOS does not look like P3.00')
    bad=[i for i in range(0,1<<24,4096) if not inside(i,(CONFIG,VAULT,MEMORY)+REGIONS) and chip[i:i+4096]!=new[i:i+4096]]
    if bad: raise SystemExit('%d blocks differ from the P3.00 used as the base, the first one at %s; nothing was written'%(len(bad),hex(bad[0])))
    bad=[i for i in range(0xa00000,0xa21000,4096) if chip[i:i+4096] not in (new[i:i+4096],published[i:i+4096],b'\xff'*4096)]
    if bad: raise SystemExit('the fTPM area already holds something else; nothing was written')
def merge(chip,new):
    r=bytearray(chip)
    for a,b in REGIONS: r[a:b]=new[a:b]
    return bytes(r)
def generic(d,apcb):
    if len(apcb)!=0x2000 or apcb[:4]!=b'APCB' or sum(apcb[:struct.unpack_from('<I',apcb,8)[0]])&255: raise SystemExit('invalid memory block')
    z,=struct.unpack_from('<H',d,0x94); r=d[0x90:0x90+z]
    if d[40:44]!=b'_FVH' or r[:4]!=b'NVAR' or r[11:23]!=b'StdDefaults\0': raise SystemExit('factory defaults not found')
    n=bytearray(b'\xff'*0x20000); n[:0x90]=d[:0x90]; n[0x8f]=0xf8; n[0x90:0x90+z]=r; n[0x1fff0:]=d[0x1fff0:0x20000]
    return bytes(n)+d[0x20000:VAULT[0]]+b'\xff'*0x20000+d[VAULT[1]:MEMORY[0]]+apcb+b'\xff'*0x2000+d[MEMORY[1]:]
if __name__=='__main__':
    a=sys.argv[1:]
    if len(a)==5 and a[0]=='merge':
        c,n=read(a[1]),read(a[2]); check(c,n,read(a[3])); r=merge(c,n)
    elif len(a)==4 and a[0]=='generic': r=generic(read(a[1]),open(a[2],'rb').read())
    elif len(a)==3 and a[0]=='compare':
        x,y=read(a[1]),read(a[2]); f=(CONFIG,VAULT,MEMORY); raise SystemExit(any(x[i:i+4096]!=y[i:i+4096] for i in range(0,1<<24,4096) if not inside(i,f)))
    else: raise SystemExit('usage: merge CHIP NEW PUBLISHED OUTPUT | generic INPUT APCB OUTPUT | compare A B')
    open(a[-1],'wb').write(r); print(hashlib.sha256(r).hexdigest(),a[-1])


import pefile,sys,capstone,re
p=pefile.PE(r"E:\Call of Duty 4 Modern Warfare\iw3sp.exe",fast_load=True); img=p.get_memory_mapped_image(); B=0x400000
md=capstone.Cs(capstone.CS_ARCH_X86,capstone.CS_MODE_32)
def s(v):
    if 0x65d000<=v<0x6e2000:
        e=img.find(b"\0",v-B,v-B+60); t=img[v-B:e]
        if len(t)>2 and all(32<=c<127 or c==10 for c in t): return repr(t.decode())
    return ""
def dis(a,n):
    print("---",hex(a))
    for i in md.disasm(img[a-B:a-B+n],a):
        m=re.findall(r"0x[0-9a-f]{6}",i.op_str); print("%x %s %s %s"%(i.address,i.mnemonic,i.op_str," ".join(filter(None,(s(int(x,16)) for x in m)))))
def func(a):
    while not (img[a-B-1]in(0xcc,0x90) and img[a-B-2] in(0xcc,0x90,0xc3)): a-=1
    return a
for k in sys.argv[1:]:
    if k[0]=="x":
        t=int(k[1:],16); print("calls",k,[hex(i+B) for i in range(0x1000,0x25c000) if img[i] in(0xe8,0xe9) and (i+5+int.from_bytes(img[i+1:i+5],"little",signed=True))&0xffffffff==t-B])
    elif k[0]=="r":
        t=int(k[1:],16); print("refs",k,[hex(m.start()+B) for m in re.finditer(re.escape(t.to_bytes(4,"little")),img)][:40])
    elif k[0]=="f": a,_,n=k[1:].partition(":"); dis(func(int(a,16)),int(n or "300",16))
    else: a,_,n=k.partition(":"); dis(int(a,16),int(n or "100",16))

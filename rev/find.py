
import pefile,sys,capstone,re
sys.path.insert(0,r"E:\ports\cod4-mod\rev")
p=pefile.PE(r"E:\Call of Duty 4 Modern Warfare\iw3sp.exe",fast_load=True); img=p.get_memory_mapped_image(); B=0x400000
md=capstone.Cs(capstone.CS_ARCH_X86,capstone.CS_MODE_32)
pat=re.compile(bytes(sys.argv[1],"latin1").decode("unicode_escape").encode("latin1"),re.S); n=int(sys.argv[2]) if len(sys.argv)>2 else 5
for m in list(pat.finditer(img[0x1000:0x25d000]))[:60]:
    a=m.start()+B+0x1000; print("%x: "%a+" ; ".join("%s %s"%(i.mnemonic,i.op_str) for i in list(md.disasm(img[a-B:a-B+40],a))[:n]))

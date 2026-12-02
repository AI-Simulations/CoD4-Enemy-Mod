
import pefile,sys
p=pefile.PE(r"E:\Call of Duty 4 Modern Warfare\iw3sp.exe",fast_load=True); img=p.get_memory_mapped_image(); B=0x400000
import struct
for k in sys.argv[1:]:
    i=-1
    while 1:
        i=img.find(b"\0"+k.encode()+b"\0",i+1)
        if i<0: break
        va=(i+1+B).to_bytes(4,"little"); j=-1
        while 1:
            j=img.find(va,j+1)
            if j<0: break
            print(k,hex(j+B),[hex(x) for x in struct.unpack("<4I",img[j:j+16])])

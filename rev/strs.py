
import pefile,sys,re
p=pefile.PE(r"E:\Call of Duty 4 Modern Warfare\iw3sp.exe",fast_load=False)
print(hex(p.OPTIONAL_HEADER.ImageBase),hex(p.OPTIONAL_HEADER.AddressOfEntryPoint),hex(p.OPTIONAL_HEADER.DllCharacteristics))
for s in p.sections: print(s.Name,hex(s.VirtualAddress),hex(s.Misc_VirtualSize),s.SizeOfRawData,round(s.get_entropy(),2))
for d in p.DIRECTORY_ENTRY_IMPORT: print(d.dll,len(d.imports),[i.name for i in d.imports][:6])
img=p.get_memory_mapped_image()
for k in sys.argv[1:]:
    for m in re.finditer(k.encode(),img):
        a=img.rfind(b"\0",0,m.start())+1; e=img.find(b"\0",m.start())
        va=a+p.OPTIONAL_HEADER.ImageBase
        refs=[hex(r.start()+p.OPTIONAL_HEADER.ImageBase) for r in re.finditer(re.escape(va.to_bytes(4,"little")),img)]
        print(hex(va),img[a:e][:120],refs[:8])

"""Load AG2.EXE into a flat relocated image. Bases: code 0, bss 0x100000, chip 0x200000, chipbss 0x300000."""
import struct,sys,os
sys.path.insert(0,os.path.dirname(__file__))
from hunk import parse
BASES=[0,0x100000,0x200000,0x300000]
def load(path='../original/AG2.EXE'):
    hs=parse(path); mem=bytearray(0x400000)
    for h,b in zip(hs,BASES):
        dat=bytearray(h['data'])
        for t,offs in h['reloc'].items():
            for o in offs:
                dat[o:o+4]=struct.pack('>I',struct.unpack('>I',dat[o:o+4])[0]+BASES[t])
        mem[b:b+len(dat)]=dat
    return mem,hs
if __name__=='__main__':
    mem,hs=load(); open('ag2.img','wb').write(mem)
    from m68kdis import dis
    open('code.s','w').write(dis(mem,0,0x25c80))
    open('chipcode.s','w').write(dis(mem,0x200000,0x200700))

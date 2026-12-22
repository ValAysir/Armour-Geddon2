import sys,struct
from capstone import *
md=Cs(CS_ARCH_M68K,CS_MODE_M68K_000); md.skipdata=True
def dis(mem,start,end,base=0):
    out=[]
    for i in md.disasm(bytes(mem[start:end]),base+start):
        out.append('%06x  %-10s %s'%(i.address,i.mnemonic,i.op_str))
    return '\n'.join(out)
if __name__=='__main__':
    d=open(sys.argv[1],'rb').read(); s=int(sys.argv[2],16); e=int(sys.argv[3],16)
    print(dis(d,s,e))

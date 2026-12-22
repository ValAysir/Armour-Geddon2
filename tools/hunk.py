import struct,sys
def parse(path):
    d=open(path,'rb').read(); p=0
    def u32():
        nonlocal p; v=struct.unpack('>I',d[p:p+4])[0]; p+=4; return v
    assert u32()==0x3f3
    while u32(): pass
    n=u32(); f=u32(); l=u32()
    sizes=[u32() for _ in range(n)]
    hunks=[]
    cur=None
    while p<len(d):
        t=u32()&0x3fffffff
        if t in(0x3e9,0x3ea):
            ln=u32()*4; cur={'type':'code' if t==0x3e9 else 'data','data':d[p:p+ln],'off':p,'reloc':{},'alloc':(sizes[len(hunks)]&0x3fffffff)*4,'flags':sizes[len(hunks)]>>30}; p+=ln; hunks.append(cur)
        elif t==0x3eb:
            ln=u32()*4; cur={'type':'bss','data':b'','off':p,'reloc':{},'alloc':ln,'flags':sizes[len(hunks)]>>30}; hunks.append(cur)
        elif t==0x3ec:
            while True:
                c=u32()
                if not c: break
                h=u32(); cur['reloc'].setdefault(h,[]).extend(struct.unpack('>%dI'%c,d[p:p+4*c])); p+=4*c
        elif t==0x3f2: pass
        elif t==0x3f0:
            while True:
                c=u32()
                if not c: break
                p+=c*4+4
        elif t==0x3f1: p+=u32()*4
        else: print('unknown hunk %x at %x'%(t,p)); break
    return hunks
if __name__=='__main__':
    for i,h in enumerate(parse(sys.argv[1])):
        print(i,h['type'],'fileoff=%x len=%x alloc=%x flags=%d'%(h['off'],len(h['data']),h['alloc'],h['flags']),{k:len(v) for k,v in h['reloc'].items()})

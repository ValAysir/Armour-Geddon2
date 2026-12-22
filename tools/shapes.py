"""Walk the 3D shape table of AG2.EXE (relocated image). See docs/FORMATS.md."""
import struct,sys,os
sys.path.insert(0,os.path.dirname(__file__))
SHAPES=0x2B4DA
def s16(m,a): return struct.unpack('>h',m[a:a+2])[0]
def s32(m,a): return struct.unpack('>i',m[a:a+4])[0]
def walk(m,start=SHAPES):
    """Yield (address, end) of each shape record, following the game's own walk at 0xBA2C."""
    a=start
    while s16(m,a)>=0:
        p=a+s16(m,a+0xe)
        while s16(m,p)>=0: p+=2
        while s16(m,p)<0: p+=2
        p+=2                      # terminator word (>=0) belongs to this record
        yield a,p
        a=p
        if a>0x53000: raise ValueError('ran off the shape table')
if __name__=='__main__':
    from load import load
    m,_=load(sys.argv[1] if len(sys.argv)>1 else '../original/AG2.EXE')
    recs=list(walk(m)); print(len(recs),'shapes, last ends',hex(recs[-1][1]))
    for a,e in recs[:6]+recs[100:103]:
        print(hex(a),hex(e-a),' '.join('%d'%s16(m,a+i) for i in range(0,0x30,2)))

def parse(m,a):
    """Decode one shape record into vertices and faces (union of all 8 draw lists)."""
    wide=s16(m,a+0x14)>=0
    vt=a+s16(m,a+0x10)
    def vertex(off):
        if wide: return tuple(s32(m,vt+off*2+4*i) for i in range(3))
        return tuple(s16(m,vt+off+2*i) for i in range(3))
    lists=[]; faces={}; used=set()
    for k in range(8):
        p=a+s16(m,a+2*k); vl=[]; fl=[]
        while s16(m,p)>=0: vl.append(s16(m,p)); p+=2
        while s16(m,p)<0:
            f=p+2+s16(m,p); p+=2      # offset is relative to the address after the word
            fl.append(f)
            if f not in faces:
                n=s16(m,f)
                idx=[s16(m,f+6+2*i) for i in range(n+1)]
                faces[f]={'front':s16(m,f+2)&0xffff,'back':s16(m,f+4)&0xffff,'idx':idx}
                used.update(idx)
        used.update(vl); lists.append({'verts':vl,'faces':fl})
    offs=sorted(used)
    return {'addr':a,'wide':wide,'header':[s16(m,a+i) for i in range(0,0x2e,2)],
            'verts':{o:vertex(o) for o in offs},'faces':faces,'lists':lists}

"""Minimal AmigaDOS OFS/FFS ADF reader."""
import struct,sys,os
BS=512
class ADF:
    def __init__(s,path):
        s.d=open(path,'rb').read(); s.ffs=bool(s.d[3]&1) if s.d[:3]==b'DOS' else None
        s.root=len(s.d)//BS//2
    def blk(s,n): return s.d[n*BS:(n+1)*BS]
    def u(s,b,o): return struct.unpack('>I',b[o:o+4])[0]
    def name(s,b): return b[BS-79:BS-79+b[BS-80]].decode('latin1')
    def ls(s,n=None):
        b=s.blk(s.root if n is None else n); out=[]
        for i in range(72):
            k=s.u(b,24+4*i)
            while k:
                e=s.blk(k); st=struct.unpack('>i',e[BS-4:])[0]
                out.append((s.name(e),k,st,s.u(e,BS-188)))
                k=s.u(e,BS-16)
        return out
    def read(s,n):
        h=s.blk(n); size=s.u(h,BS-188); out=bytearray(); b=h
        while True:
            cnt=s.u(b,8)
            for i in range(cnt):
                k=s.u(b,BS-204-4*i); db=s.blk(k)
                out+= db if s.ffs else db[24:24+s.u(db,12)]
            ext=s.u(b,BS-8)
            if not ext: break
            b=s.blk(ext)
        return bytes(out[:size])
    def walk(s,n=None,pre=''):
        for nm,k,st,sz in s.ls(n):
            if st==2: yield from s.walk(k,pre+nm+'/')
            else: yield pre+nm,k,sz
if __name__=='__main__':
    a=ADF(sys.argv[1]); print('ffs' if a.ffs else 'ofs' if a.ffs is False else 'NDOS', a.d[:4])
    if a.ffs is not None:
        for nm,k,sz in a.walk():
            print('  %-30s %d'%(nm,sz))
            if len(sys.argv)>2:
                p=os.path.join(sys.argv[2],nm); os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'wb').write(a.read(k))

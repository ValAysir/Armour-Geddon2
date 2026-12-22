"""SQ3 screen decoder (Armour-Geddon II). Column-wise word RLE: 20 columns x 1000 rows (5 planes x 200)."""
import struct,sys
import numpy as np
def decode(data, rows=1000, cols=20):
    n=struct.unpack('>H',data[:2])[0]
    c=2; w=2+n
    out=np.zeros((rows,cols),dtype=np.uint16)
    col=0; row=0
    def word():
        nonlocal w
        v=struct.unpack('>H',data[w:w+2])[0]; w+=2; return v
    while col<cols:
        b=data[c]; c+=1
        b=b-256 if b>127 else b
        if b==0:
            b=word(); b=b-65536 if b>32767 else b
        if b>=0:
            v=word(); cnt=b+1; vals=None
        else:
            cnt=-b; vals=True
        for _ in range(cnt):
            if col>=cols:
                break
            out[row,col]=word() if vals else v
            row+=1
            if row==rows: row=0; col+=1
        else: continue
        break
    return out,(c,w)
def to_chunky(out,planes=5,h=200):
    img=np.zeros((h,320),dtype=np.uint8)
    for p in range(planes):
        pl=out[p*h:(p+1)*h]
        bits=np.unpackbits(pl.astype('>u2').view(np.uint8).reshape(h,-1),axis=1)
        img|=(bits<<p).astype(np.uint8)
    return img
if __name__=='__main__':
    from PIL import Image
    for f in sys.argv[1:]:
        d=open(f,'rb').read()
        out,(c,w)=decode(d)
        n=struct.unpack('>H',d[:2])[0]
        print(f,len(d),'ctrl end',c,'expected',2+n,'data end',w)
        img=to_chunky(out)
        Image.fromarray((img*8).astype(np.uint8)).save(f.split('/')[-1]+'.gray.png')

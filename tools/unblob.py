import struct,sys
def decrunch(data, packed_end, dest_off, tab):
    buf=bytearray(data)+bytearray(0x20000)
    a0=packed_end; st={'d5':1,'a0':a0}
    def rd():
        st['a0']-=4; return struct.unpack('>I',buf[st['a0']:st['a0']+4])[0]
    def getbit():
        c=st['d5']&1; st['d5']>>=1
        if st['d5']==0:
            v=rd(); c2=v&1; st['d5']=(v>>1)|(c<<31); c=c2
        return c
    def getbits(n):
        v=0
        for _ in range(n): v=(v<<1)|getbit()
        return v
    d1=rd()
    if d1&0xff:
        getbit(); d1-=1; st['d5']>>=(d1&63)
    ln=d1>>8; a3=dest_off+ln; a2=dest_off
    lit=True if not getbit() else False
    first=True
    while True:
        if not first: lit=not getbit()
        first=False
        if lit:
            d2=0
            while True:
                x=getbits(2); d2+=x
                if x!=3: break
            for _ in range(d2+1):
                a3-=1; buf[a3]=getbits(8)
            if not a2<a3: break
        # match
        x=getbits(2); d2=x
        if x!=3:
            d3=getbits(tab[x])
        else:
            d3=getbits(tab[3] if getbit() else 7)
            while True:
                y=getbits(3); d2+=y
                if y!=7: break
        d2+=1
        for _ in range(d2+1):
            b=buf[a3+d3]; a3-=1; buf[a3]=b
        if not a2<a3: break
    return bytes(buf[dest_off:dest_off+ln])
if __name__=='__main__':
    d=open('work/BLOB','rb').read()
    data=d[0x2a8:0x2a8+0x4a18]; tab=d[0x290:0x294]
    out=decrunch(data,0x4a18,8,tab)
    print(hex(len(out)))
    open('work/blob_unpacked.bin','wb').write(data[:8]+out)

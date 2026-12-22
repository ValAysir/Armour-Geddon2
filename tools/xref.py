import struct,sys
m=open('ag2.img','rb').read()
END=0x53528
def xref(t):
    out=[]
    for a in range(0,END-4,2):
        if struct.unpack('>I',m[a:a+4])[0]==t: out.append(('abs',a))
        d=struct.unpack('>h',m[a:a+2])[0]
        if a+d==t and a>=2:
            op=struct.unpack('>H',m[a-2:a])[0]
            # mode 7 reg 2 (pc disp) in source EA
            if (op&0x3f)==0x3a: out.append(('pc',a-2))
    return out
if __name__=='__main__':
    for x in sys.argv[1:]:
        t=int(x,16); print(hex(t),[(k,hex(a)) for k,a in xref(t)])

"""Render a contact sheet of the shapes (simple orthographic painter's render) for visual checking."""
import sys,os,struct,math
sys.path.insert(0,os.path.dirname(__file__))
from load import load
from shapes import walk,parse
from PIL import Image,ImageDraw
m,_=load(sys.argv[1] if len(sys.argv)>1 else '../original/AG2.EXE')
w=struct.unpack('>32H',m[0x3946:0x3946+64]); PAL=[((x>>8&15)*17,(x>>4&15)*17,(x&15)*17) for x in w]
recs=[parse(m,a) for a,_ in walk(m)]
lo,hi=int(sys.argv[3]),int(sys.argv[4]); C=128; cols=8
img=Image.new('RGB',(cols*C,((hi-lo+cols-1)//cols)*C),(40,40,60)); d=ImageDraw.Draw(img)
yaw,pitch=math.radians(35),math.radians(25)
closed=0;tot=0
for n,s in enumerate(recs[lo:hi]):
    V={}
    for o,(x,y,z) in s['verts'].items():
        # game axes assumed: x right, y up(negative up?), z forward
        x1=x*math.cos(yaw)-z*math.sin(yaw); z1=x*math.sin(yaw)+z*math.cos(yaw)
        y1=y*math.cos(pitch)-z1*math.sin(pitch); z2=y*math.sin(pitch)+z1*math.cos(pitch)
        V[o]=(x1,y1,z2)
    if not V: continue
    r=max(max(abs(a),abs(b)) for a,b,_ in V.values()) or 1
    sc=(C/2-6)/r; ox=(n%cols)*C+C/2; oy=(n//cols)*C+C/2
    fs=sorted(s['faces'].values(),key=lambda f:-sum(V[i][2] for i in f['idx'])/max(1,len(f['idx'])))
    for f in fs:
        if not f['idx']: continue
        tot+=1; closed+=f['idx'][0]==f['idx'][-1]
        pts=[(ox+V[i][0]*sc,oy+V[i][1]*sc) for i in f['idx']]
        c=PAL[(f['front']>>10)&15]
        if len(pts)>=3: d.polygon(pts,fill=c,outline=(0,0,0))
        else: d.line(pts,fill=c)
    d.text((ox-C/2+2,oy-C/2+1),str(lo+n),fill=(255,255,255))
img.save(sys.argv[2]); print('closed',closed,'of',tot)

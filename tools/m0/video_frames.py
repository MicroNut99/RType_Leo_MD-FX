import subprocess,sys,numpy as np
f=sys.argv[1]; W,H=240,135
p=subprocess.Popen(['ffmpeg','-v','error','-i',f,'-vf','scale=%d:%d'%(W,H),'-f','rawvideo','-pix_fmt','rgb24','-'],stdout=subprocess.PIPE)
fr=[]
while True:
    b=p.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    fr.append(np.frombuffer(b,np.uint8).reshape(H,W,3)[:118,32:208].astype(np.int16))   # game area without the status line
fr=np.array(fr); n=len(fr)
d=np.array([0]+[np.abs(fr[i]-fr[i-1]).mean() for i in range(1,n)])
d2=np.array([0,0]+[np.abs(fr[i]-fr[i-2]).mean() for i in range(2,n)])
new=d>0.6
# glitch: frame far from both neighbours while the neighbours are close to each other
gl=[i for i in range(1,n-1) if d[i]>25 and d[i+1]>25 and d2[i+1]<0.5*min(d[i],d[i+1])]
print(f.split('/')[-1],'frames',n)
for s in range(0,n,150):
    seg=new[s:s+150]; 
    runs=[];c=0
    for v in seg[1:]:
        if v: runs.append(c+1); c=0
        else: c+=1
    h={k:runs.count(k) for k in sorted(set(runs))}
    print(' %5.1fs new %3d/150  holds(captured frames) %s  glitch %s'%(s/30,seg.sum(),h,[g for g in gl if s<=g<s+150]))
np.save(f.split('/')[-1]+'.gl.npy',np.array(gl))

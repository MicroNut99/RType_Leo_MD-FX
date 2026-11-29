import subprocess,numpy as np,sys
A=sys.argv[1]; ss=sys.argv[2]; t=sys.argv[3]
W,H=1920,1080
p=subprocess.run(['ffmpeg','-v','error','-ss',ss,'-t',t,'-i',A,'-f','rawvideo','-pix_fmt','gray','-'],stdout=subprocess.PIPE).stdout
fr=np.frombuffer(p,np.uint8).reshape(-1,H,W).astype(np.int16)
out=[]
for i in range(2,len(fr)-2):
    med=np.median(fr[[i-2,i-1,i+1,i+2]],axis=0)
    if np.abs(fr[i-1]-fr[i+1]).mean()>1.0: out.append('~'); continue      # not static
    d=np.abs(fr[i]-med)>40; d[1005:]=0; d[:, :300]=0; d[:,1640:]=0
    rows=np.where(d.sum(1)>12)[0]
    g=[]
    for r in rows:
        if not g or r>g[-1][-1]+3: g.append([r,r])
        else: g[-1][-1]=r
    out.append(' '.join('%d'%((a+b)//2) for a,b in g if b-a<12) or '-')
print(' | '.join(out))

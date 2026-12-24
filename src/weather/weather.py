"""Turns a day picture into fog, night or rain, roughly as physics does it."""
import numpy as np,cv2
def depth(h,w,f=None,hor=None,cam=1.4,side=11.):
    f=f or w*.9;hor=h*.56 if hor is None else hor;y=np.arange(h,dtype=np.float32)[:,None];x=np.arange(w,dtype=np.float32)[None]
    g=f*cam/np.maximum(y-hor,.5);s=f*side/np.maximum(abs(x-w/2),1);s=np.where(y<hor,s*(1+np.maximum(0,(hor-y)/h-.2)*2),s);return np.minimum(np.minimum(g,s),400).astype(np.float32)
def sky(im):
    h,w=im.shape[:2];s=cv2.resize(im,(w//4,h//4),interpolation=cv2.INTER_AREA);y=cv2.cvtColor(s,cv2.COLOR_BGR2GRAY);b=((y>150)&(s[...,0].astype(int)+12>=s[...,2])).astype(np.uint8);b[int(h//4*.56):]=0;n,l=cv2.connectedComponents(b);k=np.unique(l[0]);m=np.isin(l,k[k>0]).astype(np.float32);return cv2.resize(cv2.GaussianBlur(m,(0,0),1),(w,h))[...,None]
def fog(im,vis,rng,hor=None):
    h,w=im.shape[:2];z=depth(h,w,hor=hor);n=cv2.resize(rng.random((5,8)).astype(np.float32),(w,h),interpolation=cv2.INTER_CUBIC);t=np.exp(-3/vis*z*(.8+.4*n))[...,None];t=t*(1-sky(im));A=np.float32([1.02,1,.98])*rng.uniform(150,215)
    o=im*t+A*(1-t);return np.clip(o+rng.normal(0,1.5,o.shape),0,255).astype(np.uint8)
def night(im,rng,amb=None,boxes=(),lights=(),hor=None,blur=None):
    h,w=im.shape[:2];L=(im/255.).astype(np.float32)**2.2;z=depth(h,w,hor=hor);x=np.arange(w)[None]/w-.5;hy=(h*.56 if hor is None else hor);y=(np.arange(h)[:,None]-hy)/h
    amb=np.exp(rng.uniform(np.log(.0015),np.log(.03))) if amb is None else amb;beam=np.exp(-(x/.33)**2)*np.exp(-np.maximum(0,-(y+.02))/.05)/(1+(z/16)**2)*.9;E=(amb+beam).astype(np.float32)
    for b in boxes: # signs throw the headlights back
        c=int((b[0]+b[2])/2);cy=int((b[1]+b[3])/2);d=max(8,.6*w*.9/max(6,b[3]-b[1]));k=min(1.6,rng.uniform(4,14)/d);m=np.zeros((h,w),np.float32);cv2.ellipse(m,(c,cy),(max(2,int((b[2]-b[0])*.5)),max(2,int((b[3]-b[1])*.5))),0,0,360,1,-1);E=np.maximum(E,m*k)
    S=sky(im);o=L*E[...,None]*np.float32([.75,.95,1.1])*(1-S)+S*np.float32([1.1,1,.95])*amb*.12
    for b in lights:
        x0,y0,x1,y1=[int(max(0,v)) for v in b[:4]];p=L[y0:y1,x0:x1];m=(p.max(2)>.35)[...,None];o[y0:y1,x0:x1]=np.where(m,p*1.2,o[y0:y1,x0:x1])
    for _ in range(rng.integers(0,7)): # street lamps, windows
        c=(int(rng.uniform(0,w)),int(rng.uniform(.1,.5)*h));t=np.zeros((h,w,3),np.float32);cv2.circle(t,c,int(rng.uniform(1,5)),tuple(float(v) for v in np.float32([.45,.75,1])*rng.uniform(.6,2)),-1);o+=t
    q=cv2.resize(np.maximum(o-.6,0),(w//4,h//4),interpolation=cv2.INTER_AREA);o+=cv2.resize(cv2.GaussianBlur(q,(0,0),7)*2.5+cv2.GaussianBlur(q,(0,0),25)*1.5,(w,h))
    g=min(rng.uniform(5,9),.11/max(1e-4,float(o.mean())));o=o*g;o=np.maximum(o+rng.normal(0,1,o.shape).astype(np.float32)*np.sqrt(np.maximum(o,0)*.0012*g/6+(.006*g/6)**2),0)
    o=o/(1+np.maximum(0,o-.8)*.6);o=np.clip(o,0,1)**(1/2.2)*255;b=rng.integers(0,4) if blur is None else blur
    if b>1:k=np.zeros((b*2+1,)*2,np.float32);a=rng.uniform(0,3.14);cv2.line(k,(int(b-b*np.cos(a)),int(b-b*np.sin(a))),(int(b+b*np.cos(a)),int(b+b*np.sin(a))),1);o=cv2.filter2D(o,-1,k/k.sum())
    return cv2.GaussianBlur(np.clip(o,0,255).astype(np.uint8),(0,0),.6)
def rain(im,rng,hor=None):
    h,w=im.shape[:2];o=fog(im,rng.uniform(150,500),rng,hor).astype(np.float32)*rng.uniform(.55,.85);s=(rng.random((h//2,w//2))>.9975).astype(np.float32);n=int(rng.uniform(9,18));k=np.zeros((n,n),np.float32);cv2.line(k,(n//2-1,0),(n//2+1,n-1),1);s=cv2.resize(cv2.filter2D(s,-1,k),(w,h))[...,None];o+=s*rng.uniform(25,60)
    for _ in range(rng.integers(4,22)): # drops on the glass
        r=int(rng.uniform(.006,.022)*w);x,y=rng.integers(r,w-r),rng.integers(r,h-r);p=o[y-r:y+r,x-r:x+r];m=np.zeros(p.shape[:2],np.float32);cv2.circle(m,(r,r),int(r*.8),1,-1);m=cv2.GaussianBlur(m,(0,0),r*.15+.3)[...,None];p[:]=p*(1-m)+cv2.GaussianBlur(p,(0,0),r*.8)[::-1]*m
    return np.clip(cv2.GaussianBlur(o,(0,0),rng.uniform(.5,1)),0,255).astype(np.uint8)

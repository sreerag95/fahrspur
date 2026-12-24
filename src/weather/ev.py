import sys,os,json,numpy as np,cv2,multiprocessing as mp
W=os.path.dirname(os.path.abspath(__file__));sys.path.insert(0,W);sys.path.insert(0,W+'/../sg');sys.path.insert(1,W+'/../ai')
det,cl_,road,lane,N0,N1,ST,conds=sys.argv[1],sys.argv[2],sys.argv[3],sys.argv[4],int(sys.argv[5]),int(sys.argv[6]),int(sys.argv[7]),sys.argv[8].split(',')
det,cl_,road,lane=[os.path.abspath(q) for q in(det,cl_,road,lane)]
def work(k):
    import weather as WX,clear as CL,torch,onnxruntime as ort,ctypes as C;cv2.setNumThreads(1);torch.set_num_threads(1);os.chdir(W+'/../sg')
    import evald as E,synth as S;from dmod import load;from cls import Net;from gen import MAP
    E.m=load(det);E.n=Net(len(S.CLS));E.n.load_state_dict(torch.load(cl_));E.n.eval()
    o=ort.SessionOptions();o.intra_op_num_threads=1;RD=ort.InferenceSession(road,o);RT=ort.InferenceSession('../ai/road.onnx',o);LN=ort.InferenceSession(lane,o);LT=ort.InferenceSession('../v3/lanes.onnx',o)
    P=C.CDLL('../ai/libpercep.so');F=C.c_float;P.fs_decode.argtypes=[C.POINTER(F),C.c_int,C.c_int,C.c_int,F,F,F,F,C.POINTER(E.D),C.c_int]
    def cars(R,im):
        h,w=im.shape[:2];oh=w/1.75;oy=(h-oh)/2+h*.04;oy=min(oy,h-oh);x=cv2.resize(im[int(oy):int(oy+oh)],(672,384)).transpose(2,0,1)[None].astype(np.float32);r=np.ascontiguousarray(R.run(None,{'images':x})[0][0]);d=(E.D*100)();n=P.fs_decode(r.ctypes.data_as(C.POINTER(F)),r.shape[1],672,384,0,oy,w,oh,d,100);return [[q.x-q.w/2,q.y-q.h/2,q.x+q.w/2,q.y+q.h/2,q.p,q.k] for q in d[:n] if q.k<6]
    M=np.float32([.485,.456,.406]);D=np.float32([.229,.224,.225])
    def seg(R,im):h,w=im.shape[:2];oh=w*.6;oy=min(h-oh,h*.02);x=cv2.resize(im[max(0,int(oy)):int(oy+oh)],(640,384))[:,:,::-1];return R.run(['lane_line_seg'],{'images':((x/255-M)/D).astype(np.float32).transpose(2,0,1)[None]})[0][0,1]>.62
    L=json.load(open('lab.json'));G={}
    for i in range(N0+k*ST,N1,2*ST):
        im=cv2.imread(f'x_ThaoPN/converted/images/{i:05d}.jpg');g=L[str(i)];tc=[q for q in cars(RT,im) if q[4]>.5 and q[3]-q[1]>18];tl=seg(LT,im)
        for c in conds:
            r=np.random.default_rng(i);x={'day':lambda:im,'fog150':lambda:WX.fog(im,150,r),'fog60':lambda:WX.fog(im,60,r),'night':lambda:WX.night(im,r,boxes=g['s'],lights=()),'rain':lambda:WX.rain(im,r)}[c]();x=np.ascontiguousarray(x)
            for m in('raw','clear'):
                y=x if m=='raw' else CL.clear(x)[0];z=G.setdefault((c,m),np.zeros(12));f=E.find(y);u=set()
                for b in g['s']:
                    z[0]+=1;a=max(((E.iou(b,q),j) for j,q in enumerate(f) if q[5]==0),default=(0,0))
                    if a[0]>.4:u.add(a[1]);z[1]+=1;z[2]+=S.CLS[f[a[1]][6]]==MAP[b[4]] and f[a[1]][7]>.5
                z[3]+=sum(q[5]==0 and j not in u and q[4]>.4 and q[6]>0 and q[7]>.8 for j,q in enumerate(f))
                d=cars(RD,y);z[4]+=len(tc);uu=set()
                for b in tc:
                    a=max(((E.iou(b,q),j) for j,q in enumerate(d) if q[4]>.3),default=(0,0));z[5]+=a[0]>.4;uu.add(a[1] if a[0]>.4 else -1)
                z[6]+=sum(q[4]>.5 and j not in uu and q[3]-q[1]>25 and all(E.iou(q,b)<.3 for b in tc) for j,q in enumerate(d))
                s=seg(LN,y);kk=np.ones((7,7),np.uint8);z[7]+=(tl&(cv2.dilate(s.astype(np.uint8),kk)>0)).sum();z[8]+=tl.sum();z[9]+=(s&(cv2.dilate(tl.astype(np.uint8),kk)>0)).sum();z[10]+=s.sum();z[11]+=1
    return G
if __name__=='__main__':
    with mp.get_context('spawn').Pool(2) as p:A,B=p.map(work,range(2))
    print(f"{'':16}signs found  read right  wrong/pic | cars found  wrong/pic | lines found  lines right")
    for k in A:z=A[k]+B[k];print(f"{k[0]:8}{k[1]:8}{z[1]/z[0]:10.0%}{z[2]/z[0]:11.0%}{z[3]/z[11]:11.2f} |{z[5]/z[4]:10.0%}{z[6]/z[11]:11.2f} |{z[7]/z[8]:11.0%}{z[9]/max(1,z[10]):12.0%}   n={int(z[0])},{int(z[4])}",flush=True)

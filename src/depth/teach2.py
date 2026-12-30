exec(open('/home/claude/nv/teach.py').read().split("if __name__")[0])
import random
R=[r for r in json.load(open('/home/claude/nv/c.json')) if r[0]!='ERR'];random.seed(5);random.shuffle(R)
n=[r[0] for r in R if r[2]<50][:800];u=[r[0] for r in R if 50<=r[2]<85][:280];d=[r[0] for r in R if r[2]>=85][:220]
F=[];[F.extend(x) for x in zip(n[0::3]+[''],n[1::3]+[''],n[2::3]+[''])];X=[]
i=0
for a,b in __import__('itertools').zip_longest(n,u+d):
    X+= [a] if a else [];X+=[b] if b else []
out='/home/claude/nv/teach2.json';O=json.load(open(out)) if os.path.exists(out) else {};t0=time.time()
def two(im):
    h,w=im.shape[:2];B=[]
    global views
    q=[(0,0,w,h),((w-h)//2,0,(w-h)//2+h,h)];return q
_src=run
def run2(im):
    h,w=im.shape[:2];B=[];S=[];C=[]
    for x0,y0,x1,y1 in two(im):
        t=torch.from_numpy(cv2.cvtColor(cv2.resize(im[y0:y1,x0:x1],(640,640),interpolation=cv2.INTER_AREA),4)).permute(2,0,1)[None].float()/255
        with torch.no_grad():l,b,s=PP(M(t),torch.tensor([[x1-x0,y1-y0]]))
        k=s[0]>.25
        for li,bi,si in zip(l[0][k].tolist(),b[0][k].tolist(),s[0][k].tolist()):
            if li not in K or x1-x0<w and (bi[0]<4 or bi[2]>x1-x0-4):continue
            B.append([bi[0]+x0,bi[1]+y0,bi[2]+x0,bi[3]+y0]);S.append(si);C.append(K[li])
    if not B:return []
    B=torch.tensor(B);S=torch.tensor(S);C=torch.tensor(C);g=torch.where((C>=2)&(C<=5)&(C!=3)|(C==8),2,C);k=batched_nms(B,S,g,.6)
    return [[int(C[i]),*[round(v,1) for v in B[i].tolist()],round(float(S[i]),3)] for i in k.tolist()]
for i,f in enumerate(X):
    if f in O:continue
    O[f]=run2(cv2.imread('/home/claude/nv/'+f))
    if i%20==0:print(i,len(X),round(time.time()-t0),flush=True);json.dump(O,open(out,'w'))
json.dump(O,open(out,'w'));print('done',flush=True)

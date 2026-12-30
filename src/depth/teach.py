# strong teacher: D-FINE-X looks at the whole picture and at three close-ups
import sys,os,glob,json,time,cv2,numpy as np,torch
sys.path[:0]=['/home/claude/nv/stub','/home/claude/nv/D-FINE'];os.chdir('/home/claude/nv/D-FINE')
from src.core import YAMLConfig
from torchvision.ops import batched_nms
torch.set_num_threads(2)
cfg=YAMLConfig('configs/dfine/objects365/dfine_hgnetv2_x_obj2coco.yml',resume='/home/claude/nv/w/dfine_x_obj2coco.pth')
if 'HGNetv2' in cfg.yaml_cfg:cfg.yaml_cfg['HGNetv2']['pretrained']=False
ck=torch.load('/home/claude/nv/w/dfine_x_obj2coco.pth',map_location='cpu',weights_only=False);st=ck['ema']['module'] if 'ema' in ck else ck['model'];cfg.model.load_state_dict(st)
M=cfg.model.deploy().eval();PP=cfg.postprocessor.deploy()
# coco names -> our kinds: person bicycle car motorcycle bus truck light stop tram animal
K={0:0,1:1,2:2,3:3,5:4,7:5,9:6,11:7,6:8,15:9,16:9,17:9,18:9,19:9}
def run(im,views=None):
    h,w=im.shape[:2];q=[(0,0,w,h)]
    if views is None:c=min(h,w);q+=[(int(x),0,int(x)+c,c) for x in np.linspace(0,w-c,3)] if w>h else [(0,int(y),c,int(y)+c) for y in np.linspace(0,h-c,3)]
    B=[];S=[];C=[]
    for x0,y0,x1,y1 in q:
        t=torch.from_numpy(cv2.cvtColor(cv2.resize(im[y0:y1,x0:x1],(640,640),interpolation=cv2.INTER_AREA),cv2.COLOR_BGR2RGB)).permute(2,0,1)[None].float()/255
        with torch.no_grad():l,b,s=PP(M(t),torch.tensor([[x1-x0,y1-y0]]))
        k=s[0]>.25;l,b,s=l[0][k],b[0][k],s[0][k]
        # what a close-up cuts off at its edge does not count
        for li,bi,si in zip(l.tolist(),b.tolist(),s.tolist()):
            if li not in K:continue
            if x1-x0<w and (bi[0]<4 and x0>0 or bi[2]>x1-x0-4 and x1<w):continue
            B.append([bi[0]+x0,bi[1]+y0,bi[2]+x0,bi[3]+y0]);S.append(si);C.append(K[li])
    if not B:return []
    B=torch.tensor(B);S=torch.tensor(S);C=torch.tensor(C);g=torch.where((C>=2)&(C<=5)&(C!=3)|(C==8),2,C);k=batched_nms(B,S,g,.6)
    return [[int(C[i]),*[round(v,1) for v in B[i].tolist()],round(float(S[i]),3)] for i in k.tolist()]
if __name__=='__main__':
    F=sorted(glob.glob('rides/**/*_camera.jpg',recursive=True));out='/home/claude/nv/teach.json';O=json.load(open(out)) if os.path.exists(out) else {};t0=time.time()
    for i,f in enumerate(F):
        if f in O:continue
        O[f]=run(cv2.imread(f))
        if i%10==0:print(i,len(F),round(time.time()-t0),flush=True);json.dump(O,open(out,'w'))
    json.dump(O,open(out,'w'));print('done',flush=True)

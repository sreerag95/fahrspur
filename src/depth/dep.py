import sys,torch,cv2,numpy as np,time;sys.path.insert(0,'/home/claude/nv/Depth-Anything-V2');torch.set_num_threads(1)
from depth_anything_v2.dpt import DepthAnythingV2
m=DepthAnythingV2(encoder='vits',features=64,out_channels=[48,96,192,384]);m.load_state_dict(torch.load('/home/claude/nv/w/dav2s.pth'));m.eval()
MU=np.array([.485,.456,.406],np.float32);SD=np.array([.229,.224,.225],np.float32)
def depth(im,W=518,H=294):
    x=cv2.cvtColor(cv2.resize(im,(W,H),interpolation=cv2.INTER_AREA),4).astype(np.float32)/255;x=((x-MU)/SD).transpose(2,0,1)[None].astype(np.float32)
    with torch.no_grad():return m(torch.from_numpy(x))[0].numpy()
if __name__=='__main__':
    D='/home/claude/me/ride6/Yatra-ride-1/';T=[]
    for i in sys.argv[1:]:
        im=cv2.imread(D+i+'_camera.jpg');t=time.time();d=depth(im);print(i,d.shape,round(time.time()-t,1),d.min(),d.max());v=cv2.applyColorMap((255*np.clip(d/np.percentile(d[:200],99.5),0,1)).astype(np.uint8),cv2.COLORMAP_INFERNO);T.append(np.vstack([cv2.resize(im,(640,360)),cv2.resize(v,(640,360))]))
    cv2.imwrite('/tmp/dep.jpg',np.hstack(T))

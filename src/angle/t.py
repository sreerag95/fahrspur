import ctypes as C,cv2,numpy as np,time,sys,os
sys.path.insert(0,'/home/claude/nav/ai');os.chdir('/home/claude/nav/ai');import run
KS=float(sys.argv[1]) if len(sys.argv)>1 else 1
P=C.CDLL('/home/claude/nav/ego/libego.so');f=C.c_float
class Aim(C.Structure):_fields_=[('n',C.c_int),('yaw',f),('pitch',f),('spread',f),('points',C.c_int),('fit',C.c_int)]
P.fs_ego_new.restype=C.c_void_p;P.fs_ego.argtypes=[C.c_void_p,C.POINTER(C.c_uint8),C.c_int,C.c_int,C.c_int,f,f,f,f,f,C.c_double,C.POINTER(Aim)]
def go(fn,a,b,shift=(0,0),lanes=False,step=3):
    c=cv2.VideoCapture(fn);c.set(1,a);e=P.fs_ego_new();A=Aim();r=[];T=0;pr=run.Per(1150,1.35) if lanes else None;L=[]
    for i in range(a,b):
        ok,im=c.read()
        if not ok:break
        if i%step:continue
        if shift!=(0,0):im=cv2.warpAffine(im,np.float32([[1,0,shift[0]],[0,1,shift[1]]]),(1280,720),borderMode=cv2.BORDER_REPLICATE)
        if lanes:l,_=pr.step(im,i/25,.12,det=False);L.append((l.pitch,l.yaw))
        Y=np.ascontiguousarray(cv2.cvtColor(im,cv2.COLOR_BGR2GRAY));t=time.time();ok=P.fs_ego(e,Y.ctypes.data_as(C.POINTER(C.c_uint8)),1280,720,1280,1150,0,25,(25*KS*l.k if lanes and l.on else 0),0,i/25,C.byref(A));T+=time.time()-t;r.append((ok,A.points,A.fit,A.n,A.yaw,A.pitch,A.spread))
    d=np.degrees;q=np.array(r);print(fn,a,b,shift,'measured %.0f%%'%(q[:,0].mean()*100),'points %.0f fit %.0f'%tuple(q[:,1:3].mean(0)),'yaw %.2f pitch %.2f spread %.2f deg'%tuple(d(q[-1,4:7])),'%.1f ms'%(T/len(q)*1000),'after 3 s: %.2f %.2f'%tuple(d(q[min(len(q)-1,25),4:6])),('lanes say yaw %.2f pitch %.2f'%tuple(d(np.array(L)[-1][::-1])) if L else ''),flush=True)
for a in((0,300),(300,600),(600,900),(900,1200)):go('project_video.mp4',*a,lanes=True)
go('project_video.mp4',0,300,(60,25),lanes=True)
for a in((0,240),(240,480)):go('challenge_video.mp4',*a,lanes=True)
go('project_video.mp4',0,1250,lanes=True)
go('project_video.mp4',0,1250,(60,25),lanes=True)

import ctypes as C,cv2,numpy as np,sys,os
sys.path.insert(0,'/home/claude/nav/ai');os.chdir('/home/claude/nav/ai');sys.argv=['x','1']
src=open('/home/claude/nav/ego/t.py').read().split('for a in((0,300)')[0];exec(src)
u8=C.POINTER(C.c_uint8);V=C.c_void_p
def lib(n):
    Q=C.CDLL(n);Q.fs_new.restype=V;Q.fs_calib.argtypes=[V,f,f,C.c_int];Q.fs_lane.argtypes=[V,u8,C.c_int,C.c_int,C.c_int,f,f,f,f,f,C.POINTER(run.L)];return Q
N=lib('/tmp/newp.so');N.fs_aim.argtypes=[V,f,f];O=lib('/tmp/oldp.so')
def px(l,x,z,sh):return 640+1150*(x/z+l.th-l.yaw+l.k*z/2)
# truth: lines found by the unshifted, long-settled old code; then the same video with the phone turned
def path(l,z=25):return 640+1150*((l.l+l.r)/2/z+l.th+l.k*z/2-l.yaw)
def seq(Q,sh,ego,a=0,b=1200):
    c=cv2.VideoCapture('project_video.mp4');c.set(1,a);x=Q.fs_new();Q.fs_calib(x,.035,0,0);l=run.L();e=P.fs_ego_new();A=Aim();r=[]
    for i in range(a,b):
        ok,im=c.read()
        if i%3:continue
        if sh!=(0,0):im=cv2.warpAffine(im,np.float32([[1,0,sh[0]],[0,1,sh[1]]]),(1280,720),borderMode=cv2.BORDER_REPLICATE)
        Y=np.ascontiguousarray(cv2.cvtColor(im,cv2.COLOR_BGR2GRAY));y=Y.ctypes.data_as(u8)
        if ego:
            P.fs_ego(e,y,1280,720,1280,1150,0,25,25*l.k if l.on else 0,0,i/25,C.byref(A))
            if A.n>=8:Q.fs_aim(x,A.pitch,A.yaw)
        Q.fs_lane(x,y,1280,720,1280,1150,1.35,0,25,.12,C.byref(l));r.append((l.on,path(l),l.th-l.yaw,l.yaw,l.th,l.conf))
    return np.array(r)
T=seq(O,(0,0),False)
for sh in((0,0),(60,25),(-120,-20),(180,0)):
    for n,Q,g in(('old',O,False),('new',N,True)):
        q=seq(Q,sh,g);ok=(q[:,0]>0)&(T[:,0]>0);d=np.abs(q[ok,1]-T[ok,1]-sh[0]);print('phone turned %.0f deg'%np.degrees(np.arctan(sh[0]/1150)),n,'lane seen %.0f%%'%(ok.mean()*100),'path wrong by: middle %.0f px, worst 5%% %.0f px'%((np.median(d),np.percentile(d,95)) if ok.any() else (0,0)),'| car heading in lane th: mean %.1f max %.1f deg'%(np.degrees(q[ok,4].mean()),np.degrees(np.abs(q[ok,4]).max())) if ok.any() else '',flush=True)

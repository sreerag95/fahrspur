# learns from 1000s of real cars (NGSIM US-101, public data of the US road administration) how a car behaves before it changes into my lane
import pandas as pd,numpy as np,torch,json,sys
rng=np.random.default_rng(1);H=8
def load(f):
    d=pd.read_csv(f,usecols=['Vehicle_ID','Frame_ID','Local_X','Local_Y','v_Length','v_Class','v_Vel','Lane_ID','Preceeding']);d=d[d.Lane_ID<=5];d['x']=d.Local_X*.3048;d['y']=d.Local_Y*.3048;d['v']=d.v_Vel*.3048
    c=d.groupby('Lane_ID').x.median();print(f,c.round(2).tolist(),d.Vehicle_ID.nunique());return d,c
def samples(f,step=3):
    d,c=load(f);P=d[['Vehicle_ID','Frame_ID','y','v']].rename(columns={'Vehicle_ID':'Preceeding','y':'py','v':'pv'}).drop_duplicates(['Preceeding','Frame_ID']);d=d.merge(P,on=['Preceeding','Frame_ID'],how='left').sort_values(['Vehicle_ID','Frame_ID']);X=[];Y=[];E=[]
    for vid,g in d.groupby('Vehicle_ID'):
        g=g.drop_duplicates('Frame_ID');fr=g.Frame_ID.values
        if len(g)<60 or (np.diff(fr)!=1).any():continue
        x=g.x.values;lane=g.Lane_ID.values;v=g.v.values;gap=(g.py-g.y).values;dv=(g.pv-g.v).values
        for t in range((H-1)*2,len(g)-26,step):
            L=lane[t]
            for side in(-1,1):
                M=L+side
                if M<1 or M>5:continue
                h=x[t-(H-1)*2:t+1:2];off=(h-c[L])*side      # towards my lane is plus
                if lane[t-(H-1)*2]!=L:continue
                fut=lane[t+1:t+26];hit=np.nonzero(fut==M)[0];k=hit[0]+1 if len(hit) else 99
                X.append([*off,v[t],gap[t] if gap[t]==gap[t] and 0<gap[t]<80 else 80,dv[t] if dv[t]==dv[t] and gap[t]<80 else 0,(v[t]-v[t-(H-1)*2])/1.4]);Y.append(k);E.append((vid,t,side))
    return np.array(X,np.float32),np.array(Y),np.array(E)
def noise(X):
    X=X.copy();n=len(X);t=np.linspace(-1,0,H);X[:,:H]+=rng.normal(0,.22,(n,1))+rng.normal(0,.20,(n,1))*t+np.cumsum(rng.normal(0,.045,(n,H)),1)+rng.normal(0,.05,(n,H));m=rng.random(n)<.5;X[m,H+1]=80;X[m,H+2]=0;X[:,H]+=rng.normal(0,1,n);X[:,H+1]*=rng.normal(1,.12,n);X[:,H+2]+=rng.normal(0,1.2,n);X[:,H+3]+=rng.normal(0,.5,n);return X
MU=np.array([0]*H+[14,40,0,0],np.float32);SD=np.array([.6]*H+[7,25,3,1.2],np.float32)
def feat(X):
    X=X.copy();o=X[:,:H];return np.concatenate([(X-MU)/SD,(o[:,-1:]-o[:,:1])/.4,(o[:,-1:]-o[:,H//2:H//2+1])/.3],1)
if __name__=='__main__':
    A=samples('ng/a/0750_0805_us101_smoothed_11_.csv');B=samples('ng/b/0820_0835_us101_smoothed_11_.csv');np.savez('cut.npz',ax=A[0],ay=A[1],ae=A[2],bx=B[0],by=B[1],be=B[2]);print(A[0].shape,(A[1]<=25).mean(),B[0].shape,(B[1]<=25).mean())

from cut import *
import torch.nn as nn
torch.set_num_threads(1);torch.manual_seed(1)
z=np.load('cut.npz');ax,ay=z['ax'],z['ay'];bx,by,be=z['bx'],z['by'],z['be']
def tg(y):return np.stack([y<=12,y<=25],1).astype(np.float32)   # in 1.2 s, in 2.5 s
F=feat(ax[:1]).shape[1];net=nn.Sequential(nn.Linear(F,32),nn.ReLU(),nn.Linear(32,24),nn.ReLU(),nn.Linear(24,2));op=torch.optim.AdamW(net.parameters(),3e-3,weight_decay=1e-4)
pos=np.nonzero(ay<=25)[0];neg=np.nonzero(ay>25)[0];hard=neg[(ax[neg,H-1]>.5)|(ax[neg,H-1]-ax[neg,0]>.25)]
S=5000;sch=torch.optim.lr_scheduler.OneCycleLR(op,8e-3,S)
for i in range(S):
    k=np.concatenate([rng.choice(pos,256),rng.choice(hard,384),rng.choice(neg,384)]);w=np.concatenate([np.full(256,len(pos)/256),np.full(384,len(hard)/384),np.full(384,len(neg)/384)]);w=torch.tensor((w/w.mean())**.6,dtype=torch.float32)[:,None]
    l=(nn.functional.binary_cross_entropy_with_logits(net(torch.tensor(feat(noise(ax[k])))),torch.tensor(tg(ay[k])),reduction='none')*w).mean();op.zero_grad();l.backward();op.step();sch.step()
    if i%1000==999:print(i,round(float(l),4),flush=True)
# test on another quarter of an hour with other cars: per lane change, was it seen and how early; and how often a false word
rng=np.random.default_rng(7)
import cut;cut.rng=rng
nx=noise(bx);p=torch.sigmoid(net(torch.tensor(feat(nx)))).detach().numpy()
o=nx[:,:H];rule=np.where((o[:,-1]>.55)&((o[:,-1]-o[:,3])/.8>.35),1.,0)*(o[:,-1]-o[:,3])
def events(s,th,need=2):
    # s over samples every .3 s of the same car and side: two looks in a row
    on=(s>th).astype(int);same=np.r_[False,(be[1:,0]==be[:-1,0])&(be[1:,2]==be[:-1,2])&(be[1:,1]-be[:-1,1]<=9)]
    return on
key=be[:,0]*10+(be[:,2]+1);order=np.lexsort((be[:,1],key))
def ev(s,th):
    hit=miss=0;lead=[];false=0;prev=None;run=0;quiet=-99;T=0
    ks,ts,ys,ss=key[order],be[order,1],by[order],s[order]>th;i=0;n=len(ks)
    import itertools
    for k,g in itertools.groupby(range(n),key=lambda i:ks[i]):
        g=list(g);T+=len(g)*.3;run=0;said=-999;state=None
        chg=[ts[i]+ys[i] for i in g if ys[i]<99];real=sorted(set(chg));got={}
        for i in g:
            run=run+1 if ss[i] else 0
            if run>=2 and ts[i]-said>40:
                said=ts[i];nx_=[c for c in real if c>=ts[i]-3 and c<=ts[i]+42]
                if nx_:got.setdefault(nx_[0],(nx_[0]-ts[i])/10)
                else:false+=1
        for c in real:
            if c in got:hit+=1;lead.append(got[c])
            else:miss+=1
    return hit,miss,false/(T/3600),np.median(lead) if lead else 0
for th in(.06,.1,.15,.2,.25,.3):print('AI 2.5s',th,'seen %d missed %d false per hour of one neighbour %.1f lead %.1f s'%ev(p[:,1],th))
for th in(.2,.3,.45,.6):print('rule',th,'seen %d missed %d false/h %.1f lead %.1f'%ev(rule,th))
json.dump({'w':[l.weight.detach().numpy().round(4).tolist() for l in net if hasattr(l,'weight')],'b':[l.bias.detach().numpy().round(4).tolist() for l in net if hasattr(l,'bias')],'mu':MU.tolist(),'sd':SD.tolist()},open('cutnet.json','w'),separators=(',',':'))

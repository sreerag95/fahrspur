import sys,torch,numpy as np,types;exec(open('dep.py').read().split("if __name__")[0])
H,W=294,518
b=m.pretrained
with torch.no_grad():x0=torch.zeros(1,1+21*37,384);pe=b.interpolate_pos_encoding(x0,W,H) if False else b.interpolate_pos_encoding(x0,H,W)
print(pe.shape);b.interpolate_pos_encoding=lambda x,w,h:pe
class N(torch.nn.Module):
    def __init__(s):super().__init__();s.m=m;s.register_buffer('a',torch.tensor([.229,.224,.225]).view(1,3,1,1));s.register_buffer('u',torch.tensor([.485,.456,.406]).view(1,3,1,1))
    def forward(s,x):return s.m((x/255-s.u)/s.a)
n=N().eval();ex=torch.rand(1,3,H,W)*255
with torch.no_grad():
    t=torch.export.export(n,(ex,)).run_decompositions({});print('exported')
import coremltools as ct,coremltools.optimize as cto
q=ct.convert(t,inputs=[ct.ImageType(name='image',shape=(1,3,H,W),color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='depth')],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16,skip_model_load=True,source='pytorch')
q.short_description='Depth Anything V2 Small. Copyright its authors, Apache License 2.0.'
q.save('/home/claude/nv/DepthSee16.mlpackage')
c=cto.coreml.palettize_weights(q,cto.coreml.OptimizationConfig(global_config=cto.coreml.OpPalettizerConfig(mode='kmeans',nbits=6)));c.save('/home/claude/nv/DepthSee.mlpackage');print(c.get_spec().description)

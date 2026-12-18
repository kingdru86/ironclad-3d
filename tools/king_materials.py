"""Generate periodic 2K relief tiles for the King's 3 m UV repeat (NumPy, SciPy, Pillow)."""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image

out = Path(__file__).resolve().parents[1]/'godot/next/modules/beast-kings'
rng = np.random.default_rng(41)
size = 2048
y,x = np.indices((size,size),dtype=np.float32)


def noise(h,w):
    samples = rng.standard_normal((h,w),dtype=np.float32)
    return map_coordinates(samples, [y*h/size,x*w/size], order=3, mode='grid-wrap')


def write(name, height, strength, roughness):
    height=gaussian_filter(height,.84,mode='wrap')
    # OpenGL tangent-space convention. Image rows run downwards.
    dx=(np.roll(height,1,1)-np.roll(height,-1,1))*strength
    dy=(np.roll(height,-1,0)-np.roll(height,1,0))*strength
    normal=np.stack([dx,dy,np.ones_like(dx)],-1)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    Image.fromarray(np.rint(127.5+127.5*normal).astype('uint8')).save(out/(name+'_normal.png'))
    pigment=np.clip(201+44*height+noise(32,32)*10+noise(9,9)*12,90,255)
    rough=np.clip(roughness+.035*noise(128,128),.25,.98)
    Image.fromarray(np.rint(rough*255).astype('uint8')).save(out/(name+'_rough.png'))
    Image.fromarray(pigment.astype('uint8')).save(out/(name+'_tone.png'))


warp=noise(8,8)*18+noise(23,23)*4
fibres=map_coordinates(noise(47,640)*.46+noise(19,180)*.45+noise(55,880)*.16,
                       [y,x+warp],mode='grid-wrap',order=1)
guard = map_coordinates(noise(16,1010),[y,x+warp*.71+noise(8,8)*12],order=1,mode='grid-wrap')
clumps = noise(14,110)
write('pelt',fibres+.23*guard+.17*clumps,.72,.84-.09*guard-.045*clumps)
# Exactly 32 columns and 36 staggered rows, including across the wrap.
u=(x+warp*.28)*32/size
v=(y+noise(12,12)*6)*36/size
edge = np.abs((u+.5*np.floor(v))%1-.5)*2
along = v%1
plate = np.minimum(1-edge,1-np.abs(along-.5)*2-.32*edge**3)
rim = np.tanh(plate*7)
keel = np.exp(-edge**2*26)*np.sin(along*np.pi)
pores = noise(496,496)
write('scale',rim*.58-.42+keel*.42+pores*.054+noise(60,60)*.1,1.1,
      .75-.16*rim-.14*keel+.04*pores)
shaft=abs((x+warp*.19)%128-64)
barbs=np.sin(2*np.pi*(y*208/size+shaft/13)+noise(32,32)*2)
rachis=np.exp(-shaft*.35)
splits=np.maximum(0,noise(120,28)-1)*shaft/64
write('plume',barbs*.38+rachis+noise(77,96)*.18-.35*splits,.75,
      .69-.13*rachis+.07*barbs+.08*splits)

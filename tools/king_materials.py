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


def write(name, height, strength):
    height=gaussian_filter(height,.84,mode='wrap')
    # OpenGL tangent-space convention. Image rows run downwards.
    dx=(np.roll(height,1,1)-np.roll(height,-1,1))*strength
    dy=(np.roll(height,-1,0)-np.roll(height,1,0))*strength
    normal=np.stack([dx,dy,np.ones_like(dx)],-1)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    Image.fromarray(np.rint(127.5+127.5*normal).astype('uint8')).save(out/(name+'_normal.png'))
    pigment=np.clip(203+49*height+noise(32,32)*9,90,255)
    Image.fromarray(pigment.astype('uint8')).save(out/(name+'_tone.png'))


warp=noise(8,8)*18+noise(23,23)*4
fibres=map_coordinates(noise(47,640)*.46+noise(19,180)*.45+noise(55,880)*.16,
                       [y,x+warp],mode='grid-wrap',order=1)
write('pelt',fibres,.62)
u=(x+warp*.22)/64
v=(y+noise(12,12)*4)/56
# Overlapping rows of rounded scutes, with slightly irregular keels.
q=u+.5*np.floor(v)
edge=np.abs(q-np.floor(q)-.5)*2
plate=np.minimum(1-edge,1-np.abs(v%1-.5)*2)
write('scale',np.tanh(plate*7)*1.25-.92+noise(220,220)*.09+noise(60,60)*.12,1.16)
shaft=abs((x+warp*.19)%128-64)
barbs=np.sin(2*np.pi*(y/10+shaft/13)+noise(32,32)*2)
write('plume',barbs*.38+np.exp(-shaft*.35)+noise(77,96)*.18,.75)

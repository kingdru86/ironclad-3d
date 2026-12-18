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
# Short, interlocked undercoat and longer reflective guard hairs.
tips=np.clip((guard-.25)*1.5,0,1)*np.clip(.65+noise(64,45)*.3,0,1)
down=map_coordinates(noise(115,490),[y,x-warp*.36],order=1,mode='grid-wrap')
write('pelt',fibres+.16*guard+.16*clumps+.42*tips+.105*down,.82,
      .84-.06*guard-.14*tips-.04*clumps)
# Exactly 32 columns and 36 staggered rows, including across the wrap.
u=(x+warp*.28)*32/size
v=(y+noise(12,12)*6)*36/size
# The lower edge of each shield overhangs the next row. Use the
# previous row's centre until the curved lip has passed this texel.
edge=np.abs((u+.5*np.floor(v))%1-.5)*2
lip=.32*(1-edge**2)
over=v%1<lip
edge=np.where(over,edge,1-edge)
along=np.where(over,v%1+1,v%1)
base=.32*(1-(1-edge)**2)
end=1+.32*(1-edge**2)
t=np.clip((along-base)/(end-base),0,1)
rim=np.tanh(10*np.minimum(1-edge,np.minimum(t,1-t)))
keel=np.exp(-edge**2*21)*np.sin(t*np.pi)
scute=np.exp(-((t-.87)*12)**2)*rim
pores = noise(496,496)
write('scale',rim*.64-.47+keel*.36+.24*scute+.20*t*rim+pores*.054+noise(60,60)*.1,1.25,
      .81-.17*rim-.15*keel-.11*scute+.04*pores)
shaft=abs((x+warp*.19)%128-64)
barbs=np.sin(2*np.pi*(y*208/size+shaft/13+.001*shaft**2)+noise(32,32)*1.4)
rachis=np.exp(-shaft*.35)
splits=np.maximum(0,noise(120,28)-1)*shaft/64
vane=np.clip(1-(shaft/64)**5,0,1)
write('plume',barbs*.32*vane+rachis+.44*vane+noise(77,96)*.13-.41*splits,.82,
      .78-.16*rachis-.12*vane+.07*barbs+.08*splits)

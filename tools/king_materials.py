"""Generate periodic 2K relief tiles for the Kings (NumPy, SciPy, Pillow)."""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image
from scipy.spatial import cKDTree

out = Path(__file__).resolve().parents[1]/'godot/next/modules/beast-kings'
rng = np.random.default_rng(41)
size = 2048
y,x = np.indices((size,size),dtype=np.float32)


def noise(h,w):
    samples = rng.standard_normal((h,w),dtype=np.float32)
    return map_coordinates(samples, [y*h/size,x*w/size], order=3, mode='grid-wrap')


def write(name, height, strength, roughness, tone):
    height=gaussian_filter(height,.84,mode='wrap')
    # OpenGL tangent-space convention. Image rows run downwards.
    dx=(np.roll(height,1,1)-np.roll(height,-1,1))*strength
    dy=(np.roll(height,-1,0)-np.roll(height,1,0))*strength
    normal=np.stack([dx,dy,np.ones_like(dx)],-1)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    Image.fromarray(np.rint(127.5+127.5*normal).astype('uint8')).save(out/(name+'_normal.png'))
    pigment=np.clip(tone,62,255)
    rough=np.clip(roughness+.035*noise(128,128),.25,.98)
    Image.fromarray(np.rint(rough*255).astype('uint8')).save(out/(name+'_rough.png'))
    Image.fromarray(pigment.astype('uint8')).save(out/(name+'_tone.png'))


def pelt():
    # Long guard hairs break into shorter, interleaved locks. Warp both
    # frequencies in the same rest-space flow to keep strands together.
    curl=noise(6,10)*24+noise(15,31)*6
    def flow(h,w,k):
        return map_coordinates(noise(h,w),[y,x+curl*k],mode="grid-wrap",order=1)
    cover=flow(15,53,1)
    clusters=flow(26,125,1)
    hair=flow(31,570,1)+.42*flow(46,900,1)
    guard=flow(16,790,.82)
    tips=np.clip(guard-.13,0,1)*np.clip(.57+.4*noise(45,27),0,1)
    down=flow(95,475,-.18)
    relief=.25*cover+.18*clusters+.21*hair+.36*tips+.065*down
    write('pelt',relief,.68,.87-.09*tips-.026*cover,
          198+19*cover+13*clusters+24*hair+34*tips+6*down)


def scales():
    # Jittered staggered follicles on a torus. The gap to the next
    # centre gives an irregular groove with the same border on both sides.
    rows,cols=38,34
    j,i=np.indices((rows,cols))
    centers=np.stack([((i+.5*(j%2))%cols)/cols,j/rows],axis=-1).reshape(-1,2)
    centers=(centers+rng.uniform(-.28,.28,centers.shape)/[cols,rows])%1
    cells=cKDTree(centers,boxsize=1)
    offset=noise(12,13)*8+noise(69,65)*1.9
    coords=np.stack([x+offset,y+noise(10,13)*8],axis=-1)/size
    dist,index=cells.query(coords%1,k=2)
    distance=dist[:,:,0].astype('f')*cols
    groove=np.exp(-12*(dist[:,:,1]-dist[:,:,0]).astype('f')*cols)
    dome=np.exp(-4.6*distance**2)
    pigment=rng.standard_normal(len(centers),dtype='f')[index[:,:,0]]
    pits=noise(465,455)
    grain=noise(150,113)
    bands=noise(7,10)
    relief=.44*dome-.76*groove+.085*grain+.054*pits+.067*pigment
    write('scale',relief,1.36,.86+.07*groove-.078*dome+.034*grain,
          210+18*pigment-100*groove+11*grain+6*pits+17*bands)


def plume():
    # Slender quill with curved barb groups and intermittent gaps.
    shaft=abs((x+noise(8,8)*4)%128-64)
    barbs=np.sin(2*np.pi*(y*208/size+shaft/13+.001*shaft**2)+noise(32,32)*1.4)
    rachis=np.exp(-shaft*.35)
    splits=np.maximum(0,noise(120,28)-1)*shaft/64
    vane=np.clip(1-(shaft/64)**5,0,1)
    write('plume',barbs*.31*vane+rachis+.41*vane+noise(77,96)*.12-.42*splits,.8,
          .85-.13*rachis-.09*vane+.055*barbs+.09*splits,
          177+35*vane+24*rachis+18*barbs-52*splits+12*noise(24,36))


if __name__=='__main__':
    pelt()
    scales()
    plume()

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
    # Taper individual banded fibres from dark roots to pale tips. Each
    # strand is defined in the unwarped tile, then bent with its neighbours.
    # Separate random stream so edits to the groom leave the scales alone.
    brush=np.random.default_rng(113)
    hairs=np.zeros_like(x)
    loft=np.zeros_like(x)
    for count,length,width in [(24000,48,1.25),(12500,98,1.0),(3100,146,.78)]:
        sx,sy=brush.uniform(0,size,(2,count,1))
        bend=brush.normal(0,length*.047,(count,1))
        t=np.arange(length)[None,:]/length
        path=sx+bend*t*(1.7-t)
        line=(sy.astype(int)+np.arange(length))%size
        taper=np.maximum(.02,np.minimum(1-t,t*4)*1.5)
        band=brush.uniform(.38,.76,(count,1))
        ink=brush.normal(0,25,(count,1))+35*np.exp(-((t-band)*8)**2)-19
        for shift in (-1,0,1,2):
            col=np.floor(path).astype(int)+shift
            alpha=np.clip(width*taper+.45-abs(col-path),0,1)
            pos=(line,col%size)
            hairs[pos]+=alpha*(ink-hairs[pos])
            loft[pos]=np.maximum(loft[pos],alpha)
    warped=[y,x+curl]
    hairs=map_coordinates(hairs,warped,order=1,mode="grid-wrap")
    loft=map_coordinates(loft,warped,order=1,mode="grid-wrap")
    relief=.19*cover+.14*clusters+.13*hair+.24*tips+.06*down+.48*loft
    write('pelt',relief,.63,.87-.09*tips-.026*cover-.057*loft,
          205+16*cover+13*clusters+16*hair+28*tips+6*down+hairs)


def scales():
    # Staggered scale centres on a torus. The gap to the next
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
    # Raised granular centres and worn rims. Keep the hinge softer and
    # less reflective than the exposed keratin. No directional light in tone.
    grain_tip=np.clip(.9*pits-.18,0,1)*(1-groove)
    rim=np.exp(-((groove-.23)*8)**2)
    speckle=np.clip((grain+bands*.35-1.02)*1.7,0,1)*dome
    relief=.50*dome-.55*groove+.08*rim+.078*grain+.12*grain_tip+.048*pigment
    write('scale',relief,1.24,.845+.09*groove-.085*dome+.034*grain+.045*grain_tip,
          208+21*pigment-78*groove+9*rim+10*grain+8*pits+19*bands-53*speckle)


def plume():
    # Slender quill with curved barb groups and intermittent gaps.
    shaft=abs((x+noise(8,8)*4)%128-64)
    barbs=np.sin(2*np.pi*(y*208/size+shaft/13+.001*shaft**2)+noise(32,32)*1.4)
    rachis=np.exp(-shaft*.35)
    splits=np.maximum(0,noise(120,28)-1)*shaft/64
    vane=np.clip(1-(shaft/64)**5,0,1)
    # Fine barbules fan from either side of the rachis. Broken edges
    # alternate along the vane instead of repeating a solid pinstripe.
    fine=np.sin(2*np.pi*(y*449/size+shaft/6+.002*shaft**2)+noise(57,21))
    fray=np.clip(splits+.18*noise(55,17),0,1)*(1-rachis)
    fan=(.23*barbs+.16*fine)*vane
    write('plume',fan+.86*rachis+.31*vane+noise(77,96)*.08-.45*fray,.78,
          .84-.13*rachis-.09*vane+.18*fan+.095*fray,
          183+30*vane+28*rachis+74*fan-61*fray+12*noise(24,36))


if __name__=='__main__':
    pelt()
    scales()
    plume()

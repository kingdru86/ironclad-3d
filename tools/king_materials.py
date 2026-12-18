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
    for count,length,width in [(28000,52,1.5),(16400,104,1.4),(4400,163,1.05)]:
        sx,sy=brush.uniform(0,size,(2,count,1))
        bend=brush.normal(0,length*.047,(count,1))
        t=np.arange(length)[None,:]/length
        path=sx+bend*t*(1.7-t)
        line=(sy.astype(int)+np.arange(length))%size
        taper=np.maximum(.02,np.minimum(1-t,t*4)*1.5)
        band=brush.uniform(.38,.76,(count,1))
        ink=brush.normal(0,29,(count,1))+49*np.exp(-((t-band)*7)**2)-27
        for shift in (-1,0,1,2):
            col=np.floor(path).astype(int)+shift
            alpha=np.clip(width*taper+.45-abs(col-path),0,1)
            pos=(line,col%size)
            hairs[pos]+=alpha*(ink-hairs[pos])
            loft[pos]=np.maximum(loft[pos],alpha)
    warped=[y,x+curl]
    hairs=map_coordinates(hairs,warped,order=1,mode="grid-wrap")
    loft=map_coordinates(loft,warped,order=1,mode="grid-wrap")
    # A few larger, flowing locks survive the first mip levels. Their
    # seams break up into smaller fibres at the ends. Keep the scale RNG
    # stream unchanged by reusing the existing periodic fields.
    lay = x + curl + 7*cover + 2*clusters
    bundle = np.sin(2*np.pi*(lay*33/size + y*3/size) + .44*cover)
    parting = np.clip((-bundle-.37)*1.65,0,1)**2 * np.clip(.52-.35*clusters,0,1)
    wisp = np.clip(guard*.7 + hair*.34,0,1)*np.clip(.56+.38*cover,.06,1)
    volume = .55*cover+.42*clusters+.35*bundle-1.4*parting
    relief = volume+.18*hair+.35*tips+.07*down+.53*loft+.33*wisp
    # Split the long guard hairs from the clump beneath them. A wrapped
    # band pass adds no directional light or change to the coarse mip.
    fringe = loft - gaussian_filter(loft, (3.2, 1.4), mode='wrap')
    strands = hairs - gaussian_filter(hairs, (3.2, 1.4), mode='wrap')
    write('pelt',relief+.21*fringe,.72,
          .85-.094*tips-.04*volume-.048*loft-.054*wisp-.048*fringe,
          199+28*volume+20*hair+28*tips+8*down+hairs+24*wisp+.21*strands)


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
    # Fine keratin ridges wrap each scale independently. Keep the hinges
    # smooth and catch small pits only on the exposed crown.
    growth = np.sin(distance*36 + .48*grain + pigment)*dome*(1-groove)
    pore = np.clip(-.75*pits-.52,0,1)*dome
    relief += .048*growth-.086*pore
    write('scale',relief,1.30,.845+.09*groove-.085*dome+.034*grain+
          .045*grain_tip+.066*pore-.026*growth,
          208+21*pigment-78*groove+9*rim+10*grain+8*pits+19*bands-
          53*speckle+9*growth-19*pore)


def feather_cell(u, v, row, cells):
    # Wrap the row *before* offsetting its columns. Otherwise a vertical
    # repeat changes the seed of the feathers that straddle the tile edge.
    wrapped = row.astype(int) % cells.shape[0]
    column = u + .5 * wrapped
    i = np.floor(column)
    r = cells[wrapped, i.astype(int) % cells.shape[1]]
    lateral = column - i - .5
    d = abs(lateral)
    tip = .98 + .095*r[..., 0] - 1.7*d**2 - 2.1*d**4
    return lateral, tip - (v - row), r


def plume():
    # A staggered coat of individually curved vanes. Evaluate the next
    # row through the gaps between the tips. Both axes wrap (even rows).
    u = (x + 14*noise(5,7) + 3*noise(18,25)) * (12/size)
    v = (y + 18*noise(7,6) + 3*noise(18,15)) * (8/size)
    cells = rng.uniform(-1,1,(8,12,4)).astype('f')
    # Select the overlying feather until its rounded edge ends.
    row = np.floor(v-.08)
    lateral,depth,r = feather_cell(u, v, row, cells)
    exposed = depth < 0
    lower,edge,values = feather_cell(u, v, row+1, cells)
    lateral = np.where(exposed,lower,lateral)
    depth = np.where(exposed,edge,depth)
    r = np.where(exposed[:,:,None],values,r)
    span = np.clip(1-depth,0,1)
    d = abs(lateral - (.053*r[:,:,1]+.04)*(1-span)*span*3)
    shaft = np.exp(-d*(43+68*span))*np.clip(depth*9,0,1)
    # Vary barb spacing and rake on each feather. Form small splits
    # along the lines of growth, strongest on the outer, worn edge.
    along = v-row-exposed - .56*d - .69*d*d + .06*lateral*r[:,:,2]
    phase = along*(29+3*r[:,:,1]) + .12*noise(31,42)
    group = np.sin(2*np.pi*phase)
    barb = np.sin(2*np.pi*(phase*2.28+.13*noise(52,38)))
    fan = (.20*group+.088*barb)*(1-shaft)
    notch = np.clip((np.cos(phase*1.79+2*r[:,:,1])-.82)*6,0,1)
    splits = notch*np.clip(3.2*d-.62,0,1)
    rim = np.exp(-((depth-.046)*31)**2)
    lip = np.exp(-depth*43)
    shoulder = np.clip(1-3.1*d*d,0,1)
    volume = .55*shoulder+.29*span+.94*shaft+.19*rim-.82*lip
    # Keep the shaft smooth. Use the existing phase for fine vane grooves
    # so they follow the bend and terminate at breaks in each feather.
    grooves = np.clip(-barb-.42,0,1)*(1-shaft)*(1-splits)
    write('plume',volume+fan-.54*splits-.11*grooves+.042*noise(73,82),.77,
          .85-.12*shaft-.074*shoulder+.16*fan+.085*splits+.054*grooves,
          172+23*shoulder+13*span+38*shaft+23*rim-38*lip
          +15*r[:,:,3]+84*fan-49*splits+9*noise(19,36)-17*grooves)


if __name__=='__main__':
    pelt()
    scales()
    plume()

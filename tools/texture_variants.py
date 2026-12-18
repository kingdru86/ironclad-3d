"""Bake mobile maps from the source textures. Run before Godot import."""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "godot/next/modules"


def halve(pixels):
    height, width = pixels.shape[:2]
    return pixels.reshape(height//2,2,width//2,2,*pixels.shape[2:]).mean((1,3))


def bake(source, role):
    with Image.open(source) as image:
        assert image.size in ((2048,2048),(1024,1024)), source
        pixels = np.asarray(image, dtype=np.float32)/255
    if role=="normal":
        vec = halve(2*pixels[:,:,:3]-1)
        vec /= np.maximum(np.linalg.norm(vec,axis=-1,keepdims=True),1e-6)
        small = .5+.5*vec
    elif role=="tone":
        # Box filter in linear light so pale hair tips don't turn grey.
        linear = np.where(pixels <= .04045,pixels/12.92,((pixels+.055)/1.055)**2.4)
        avg = halve(linear)
        small = np.where(avg <= .0031308,12.92*avg,1.055*avg**(1/2.4)-.055)
    else:
        small = halve(pixels)
        # Average microfacet width. Keep occlusion and metalness linear.
        if role=="orm":
            small[:,:,1] = np.sqrt(halve(pixels[:,:,1]**2))
        else:
            small = np.sqrt(halve(pixels**2))
    dest = source.parent/f"maps_{small.shape[0]}"/source.name
    dest.parent.mkdir(exist_ok=True)
    Image.fromarray(np.rint(255*small.clip(0,1)).astype('uint8')).save(dest)


if __name__ == '__main__':
    for family in ("scale","plume","pelt"):
        for role in ("tone","normal","rough"):
            bake(ROOT/"beast-kings"/f"{family}_{role}.png",role)
    for name,role in [("Fibers and scars","normal"),("Mottled hide","tone"),
                      ("Occlusion Roughness Metallic","orm")]:
        bake(ROOT/"foundry-west"/f"BayHorse_{name}.png",role)
    for layer,role in [("albedo","tone"),("normal","normal"),("roughness","rough")]:
        bake(ROOT/"foundry-west/grass"/f"1024_{layer}.png",role)

IRONCLAD  /  COMBAT ART

All PNGs use RGBA transparency. The preview shows sample labels.
The game supplies all text.

status, skills, passives, potions    64 x 64
bosses                              256 x 256
bars, frames                        256 x 32
bars_64                             64 x 64

Render Life (red) or Energy (blue) as a full bar. To display a fraction,
clip horizontally inside the end caps from x=10 to x=246. Preserve the
outer frame by masking only the interior between y=7 and y=25.
Draw Barrier (white-blue) or Fortify (gold) at the same origin and size.
Each overlay has a transparent center. Use bars_64 for square icon slots.

Center enemy names in frames at (128,16). Keep text within 216 x 18 px.
For a boss portrait, place the boss frame immediately below the portrait.

Regular   #ABB4BF
Elite     #269AFF
Enhanced  #BB58FF
Boss      #FF781B
Uber      #FF283C
World     #FFCE39

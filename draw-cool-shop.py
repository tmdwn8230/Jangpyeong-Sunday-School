"""Re-render existing original garment geometry on the 288x496 lattice.
Uses cool charcoal linework and cooler material gradients, preserving IDs and fit."""
from pathlib import Path
s=Path('draw-pixel-wardrobe.py').read_text()
s=s[:s.index('# The same hand-drawn base grid')]
s=s.replace('W,H=144,248','W,H=288,496').replace('round(x*2),round(y*2)','round(x*4),round(y*4)').replace('round(i*2)','round(i*4)').replace('width*1.7','width*3.2').replace('width*1.5','width*2.8').replace('(43,29,25),.70','(63,58,71),.84').replace('(55,40,35),.34','(71,66,85),.28').replace('(255,249,234),.25','(246,247,255),.25').replace('(255,250,244),.52','(251,251,255),.52')
s=s.replace('Y,X=np.mgrid[:H,:W].astype(float)','Y,X=np.mgrid[:H,:W].astype(float)/2').replace('distance_transform_edt(mask);','distance_transform_edt(mask)/2;')
s=s.replace("if key=='puffer':\n  dt=ImageDraw.Draw(result)","if False and key=='puffer':\n  dt=ImageDraw.Draw(result)")
s=s.replace("(95,81,73),.20","(85,91,115),.20").replace("(255,253,244),.40","(248,250,255),.40").replace("#f7f2e5","#f4f6fa").replace("(92,78,71)","(63,58,71)").replace("(213,207,199)","(216,223,234)").replace("(41,28,29)","(63,58,71)")
s=s.replace("im.size==(144,248)","im.size==(288,496)").replace("sheet(layers,(144,248)","sheet(layers,(288,496)").replace("sheet(rear[:66],(144,248)","sheet(rear[:66],(288,496)").replace('village-pixel-items.webp','village-cool-items.webp').replace('village-pixel-hair-back.webp','village-cool-hair-back.webp').replace('village-pixel-icons.webp','village-cool-icons.webp').replace('method=5','method=3')
# Existing eye/blush graphics are superseded by the new facial system at render time.
exec(compile(s,'draw-pixel-wardrobe.py','exec'))

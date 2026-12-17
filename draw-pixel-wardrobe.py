"""Hand-authored pixel wardrobe. All garments share the approved avatar's 144 x 248 detailed pixel grid (72 x 124 logical body anchors).
No screenshot pixels are used for inventory, its icons, or its clothing layers.
"""
from PIL import Image, ImageDraw
import numpy as np
from scipy.ndimage import distance_transform_edt
import json,sys,math
W,H=144,248
# Draw on the actual 2x sprite lattice, not a nearest-neighbor enlargement.
class PixelDraw:
 def __init__(self,im):self.d=ImageDraw.Draw(im)
 def points(self,xy):
  if isinstance(xy[0],(list,tuple)):return [(round(x*2),round(y*2)) for x,y in xy]
  return tuple(round(i*2) for i in xy)
 def polygon(self,xy,fill=None,outline=None,width=1):
  self.d.polygon(self.points(xy),fill=fill,outline=outline,width=max(1,round(width*1.7)))
 def line(self,xy,fill=None,width=1):
  self.d.line(self.points(xy),fill=fill,width=max(1,round(width*1.5)))
 def rectangle(self,xy,fill=None,outline=None,width=1):
  self.d.rectangle(self.points(xy),fill=fill,outline=outline,width=max(1,round(width*1.7)))
 def ellipse(self,xy,fill=None,outline=None,width=1):
  self.d.ellipse(self.points(xy),fill=fill,outline=outline,width=max(1,round(width*1.7)))
def D(im):return PixelDraw(im)

def blank():return Image.new("RGBA",(W,H))
def rgb(h):return tuple(int(h.lstrip('#')[i:i+2],16) for i in (0,2,4))
def mix(a,b,t):return tuple(round(x*(1-t)+y*t) for x,y in zip(a,b))
def shades(h):
 c=rgb(h);return mix(c,(43,29,25),.70),mix(c,(55,40,35),.34),c,mix(c,(255,249,234),.25),mix(c,(255,250,244),.52)
def poly(d,pts,fill,outline=None):d.polygon(pts,fill=fill,outline=outline)
def line(d,pts,fill,w=1):d.line(pts,fill=fill,width=w)
def box(d,coords,fill,outline=None):d.rectangle(coords,fill=fill,outline=outline)
def ellipse(d,coords,fill,outline=None):d.ellipse(coords,fill=fill,outline=outline)
def clip_overlay(im,overlay):
 from PIL import ImageChops
 overlay.putalpha(ImageChops.multiply(overlay.getchannel('A'),im.getchannel('A')));im.alpha_composite(overlay)
def soften(points,r=.9):
 out=[]
 for i,p in enumerate(points):
  prev=points[(i-1)%len(points)];nxt=points[(i+1)%len(points)]
  a=math.hypot(prev[0]-p[0],prev[1]-p[1]);b=math.hypot(nxt[0]-p[0],nxt[1]-p[1])
  if min(a,b)<.01:continue
  da=min(r,a*.32);db=min(r,b*.32)
  u=(p[0]+(prev[0]-p[0])*da/a,p[1]+(prev[1]-p[1])*da/a)
  v=(p[0]+(nxt[0]-p[0])*db/b,p[1]+(nxt[1]-p[1])*db/b)
  out.extend((u,((u[0]+2*p[0]+v[0])/4,(u[1]+2*p[1]+v[1])/4),v))
 return out
def hair(key,hex):
 o,s,c,h,hi=shades(hex);back=blank();f=blank();bd=D(back);d=D(f)
 long=key in ('straight-long','center-long','wave-bangs','wave-center','side-pony-bangs','side-pony')
 wave='wave' in key;pony='pony' in key;center=key in ('center-long','wave-center','side-pony')
 # The back layer has no skin or face painted in, so ears and clothing remain in front.
 if key=='round-bob':
  poly(bd,[(8,27),(8,15),(13,7),(23,2),(45,2),(57,7),(63,17),(64,37),(60,45),(55,49),(46,49),(43,45),(28,45),(24,49),(15,47),(10,42)],c,o)
  poly(bd,[(9,30),(15,37),(18,45),(24,47),(23,41),(13,28)],s)
 if long:
  if wave:
   pts=[(8,23),(11,11),(22,4),(50,4),(61,11),(64,22),(63,38),(65,47),(70,54),(70,59),(66,64),(70,70),(69,75),(64,79),(59,78),(54,72),(55,66),(51,61),(48,54),(24,54),(21,61),(17,66),(18,72),(13,78),(8,79),(3,75),(2,70),(6,64),(2,59),(2,54),(7,47),(9,38)]
  elif pony:
   pts=[(10,25),(12,12),(22,4),(51,4),(61,13),(63,26),(60,34),(63,39),(65,48),(63,56),(67,61),(67,67),(63,72),(55,74),(48,70),(47,64),(50,55),(49,47),(23,47),(16,42),(10,37)]
  else:
   pts=[(8,21),(11,10),(21,3),(51,3),(61,10),(64,21),(63,37),(64,50),(65,68),(68,75),(63,78),(59,76),(55,79),(49,77),(43,79),(36,77),(30,79),(24,77),(17,79),(11,77),(7,79),(3,74),(7,66),(8,49),(9,37)]
  poly(bd,soften(pts,2.15 if wave else 1.15),c,o)
  if wave:
   for a in (0,1):
    tr=lambda p:(71-p[0],p[1]) if a else p
    poly(bd,[tr(p) for p in [(9,34),(15,43),(13,49),(8,55),(9,60),(14,65),(12,70),(9,73),(13,76),(16,72),(16,66),(11,59),(12,55),(17,49),(16,43)]],s)
    line(bd,[tr(p) for p in [(11,40),(10,46),(5,54),(5,58),(11,65),(8,71),(8,75)]],h,2)
    line(bd,[tr(p) for p in [(16,47),(18,54),(16,59),(20,64),(20,70)]],hi)
  elif pony:
   poly(bd,[(53,31),(57,42),(56,50),(59,58),(57,66),(60,70),(64,66),(63,61),(60,56),(62,49),(60,39)],s)
   line(bd,[(57,39),(59,46),(58,52),(61,59),(60,65)],h,2)
   box(bd,(56,36,64,38),s,o)
  else:
   for x in (10,15,21,50,56,61):
    line(bd,[(x,35),(x-1,48),(x+1,65),(x-1,74)],s if x in (10,21,50,61) else h,2 if x in (15,56) else 1)
 # Forehead and fringe. Always finishes before the ear line; shape rather than a cut rectangle.
 top=[(8,24),(8.5,19),(10,14),(12.5,10.5),(16,7.2),(20,5),(25,3),(30,1.7),(36,1.3),(42,1.8),(47,3),(52,5),(56,7.7),(59.3,11.5),(62,16),(63.4,20),(64,24)]
 if key=='slick':
  top=[(7,23),(9,13),(13,10),(16,7),(24,6),(28,2),(46,2),(54,5),(59,8),(63,14),(64,23)]
  fringe=[(63,32),(59,29),(56,21),(50,18),(47,13),(38,12),(29,14),(23,18),(16,22),(12,30),(8,32)]
 elif key=='curl-short':
  top=[(5,22),(7,15),(12,13),(12,8),(17,8),(21,4),(27,5),(30,1),(36,3),(41,0),(47,3),(53,3),(55,7),(61,7),(62,13),(66,16),(66,23)]
  fringe=[(62,32),(58,30),(56,24),(52,28),(46,25),(43,30),(37,25),(32,29),(27,24),(23,28),(18,23),(13,28),(9,32),(7,29)]
 elif center:
  fringe=[(64,31),(60,34),(57,31),(56,25),(51,20),(47,15),(42,13),(36,16),(32,12),(26,14),(20,19),(16,24),(14,31),(10,34),(7,31)]
 elif key=='side-bangs':
  fringe=[(64,30),(60,32),(56,26),(50,27),(43,23),(35,16),(31,15),(30,23),(26,27),(24,19),(19,24),(13,30),(7,32)]
 elif key in ('wave-bangs','side-pony-bangs'):
  fringe=[(64,31),(60.8,34),(58,31.2),(56.4,29),(54,29.7),(51.7,28.3),(48.4,26.2),(45.3,24.2),(43,18.2),(42.8,24.7),(41.2,27),(38.5,26.5),(36.6,22.2),(36,17.5),(34.6,25.8),(32.2,27.7),(30.2,25.6),(28.6,18.8),(27.6,23.7),(25.5,25.1),(23.2,22.2),(22.4,17.9),(19.4,23),(16.6,28.3),(13.3,32.4),(8,32)]
 else:
  fringe=[(64,30),(60,34),(56,26),(51,27),(45,27),(44,22),(42,27),(35,27),(34,21),(31,26),(25,26),(25,23),(22,26),(16,26),(13,32),(7,32)]
 poly(d,soften(top+fringe,.85),c,o)
 # Hand-drawn strand clusters and highlights inside the crown, clipped to its outline.
 detail=blank();dd=D(detail)
 poly(dd,[(9,15),(18,7),(27,4),(36,4),(31,7),(19,11),(14,17),(12,23),(9,24)],h)
 poly(dd,[(46,5),(54,8),(60,15),(63,25),(58,22),(54,14),(48,9)],s)
 if key=='slick':
  for j in range(5):line(dd,[(14+j*4,18-j),(22+j*4,12-j),(32+j*4,8-j)],h if j%2 else s)
 elif key=='curl-short':
  for x,y in [(14,15),(22,10),(33,8),(42,8),(52,10),(59,17),(31,18),(45,18)]:
   line(dd,[(x-3,y+3),(x-3,y),(x,y-2),(x+3,y),(x+2,y+3)],s,2);line(dd,[(x-2,y),(x,y-1),(x+2,y)],h)
 else:
  for x,y in [(19,12),(27,9),(34,9),(43,10),(50,13)]:
   line(dd,[(x,y),(x-2,y+5),(x-2,y+9)],h,2)
   line(dd,[(x+4,y+1),(x+4,y+5),(x+6,y+11)],s)
  if key in ('wave-bangs','side-pony-bangs','crop-bangs','straight-long'):
   for x in [22,32,40,48]:line(dd,[(x,15),(x+1,23),(x+2,26)],s)
 clip_overlay(f,detail)
 # Copy only the exterior outline as a clean, dark pixel seam (no screenshot halos).
 return back,f
def bodytop(key,hex):
 o,s,c,h,hi=shades(hex);im=blank();d=D(im)
 if key=='puffer':s=mix(c,(95,81,73),.20);h=mix(c,(255,253,244),.40)
 # Neck x28..44, shoulders y52..57, sleeve openings y83..88, body hem y88.
 pts=[(26,52),(29,53),(34,55),(38,55),(43,53),(46,52),(52,54),(56,57),(60,63),(63,72),(65,81),(64,86),(61,88),(55,88),(52,85),(51,89),(21,89),(20,85),(17,88),(11,88),(8,86),(7,81),(9,72),(12,63),(16,57),(20,54)]
 poly(d,soften(pts,.8),c,o)
 poly(d,[(16,58),(12,63),(9,74),(9,83),(12,86),(16,86),(17,82),(15,75),(17,63)],s)
 poly(d,[(56,58),(60,64),(63,75),(63,83),(60,86),(56,86),(55,82),(57,75),(55,63)],s)
 poly(d,[(22,59),(24,63),(23,80),(24,86),(46,86),(49,80),(48,66),(51,59),(52,85),(50,88),(22,88),(20,85)],s)
 poly(d,[(24,59),(27,57),(45,57),(48,60),(47,78),(46,84),(26,84),(24,78)],c)
 line(d,[(21,60),(19,71),(20,83)],o);line(d,[(51,60),(53,71),(52,83)],o)
 if key=='puffer':
  poly(d,[(24,53),(27,51),(31,53),(36,55),(41,53),(45,51),(48,53),(48,57),(43,60),(36,62),(29,60),(24,57)],h,o)
  line(d,[(27,54),(31,56),(36,58),(41,56),(45,54)],s)
  for y in (64,72,80):
   line(d,[(21,y),(28,y+1),(36,y+1),(44,y+1),(51,y)],s)
   line(d,[(11,y-1),(17,y+1),(19,y+1)],s);line(d,[(53,y+1),(60,y-1)],s)
   line(d,[(25,y-2),(34,y-2)],h);line(d,[(39,y-2),(47,y-2)],h)
  line(d,[(36,61),(36,88)],o);line(d,[(37,62),(37,87)],hi);box(d,(35,62,37,64),s)
 elif key=='jacket':
  poly(d,[(26,51),(36,56),(30,64),(23,57)],s,o);poly(d,[(46,51),(36,56),(42,64),(49,57)],s,o)
  line(d,[(36,56),(36,88)],o)
  for x in (25,39):
   box(d,(x,64,x+9,73),c,o);line(d,[(x,66),(x+9,66)],h)
  line(d,[(22,84),(50,84)],s)
 elif key in ('hoodie','logo-hood'):
  poly(d,[(24,54),(28,51),(44,51),(48,54),(45,59),(36,66),(27,59)],s,o)
  poly(d,[(29,53),(43,53),(42,57),(36,62),(30,57)],h,o)
  line(d,[(33,61),(33,72)],s);line(d,[(39,61),(39,72)],s)
  poly(d,[(29,77),(43,77),(47,83),(46,86),(26,86),(25,83)],h,s)
  if key=='logo-hood':
   line(d,[(28,67),(32,65),(40,65),(44,67)],hi);box(d,(31,68,41,72),h);line(d,[(33,70),(39,70)],hi)
 elif key=='knit':
  poly(d,[(28,52),(31,54),(36,56),(41,54),(44,52),(45,55),(42,59),(36,60),(30,59),(27,55)],h,o)
  box(d,(34,57,38,68),h,s)
  for y in (59,62,65):box(d,(36,y,37,y),o)
  for x in range(23,51,3):line(d,[(x,85),(x,88)],s)
 for x in (12,15,57,60):line(d,[(x,86),(x,87)],h)
 return im
def bottom(key,hex):
 o,s,c,h,hi=shades(hex);im=blank();d=D(im)
 if key=='pleats':
  poly(d,[(20,88),(52,88),(56,103),(48,105),(38,105),(32,106),(24,105),(16,103)],c,o)
  box(d,(21,88,51,91),s,o)
  for x1,x2 in [(24,20),(30,28),(36,36),(42,44),(48,52)]:line(d,[(x1,92),(x2,104)],s);line(d,[(x1+1,92),(x2+1,104)],h)
  return im
 flare=key=='flare';wide=key in ('wide','black-pants');lx=16 if wide else 19;rx=71-lx
 pts=[(21,88),(51,88),(54,96),(54,106),(rx if flare or wide else 52,121),(39,121),(37,99),(35,99),(33,121),(lx if flare or wide else 19,121),(18,106),(18,96)]
 if flare:pts=[(22,88),(50,88),(52,95),(49,107),(55,121),(38,121),(36,100),(34,100),(32,121),(17,121),(23,107),(20,95)]
 poly(d,soften(pts,.8),c,o)
 box(d,(22,88,50,91),s,o);line(d,[(36,92),(36,98)],s)
 line(d,[(21,94),(20,103),(lx+2,119)],s);line(d,[(50,94),(51,103),(rx-2,119)],s)
 line(d,[(29,101),(28,115),(29,119)],h,2);line(d,[(43,101),(44,115),(43,119)],h,2)
 if key in ('denim','flare'):
  line(d,[(23,94),(29,97),(32,97)],s);line(d,[(49,94),(43,97),(40,97)],s);box(d,(35,92,36,93),hi)
 if wide:line(d,[(19,113),(24,116),(29,118)],s);line(d,[(53,113),(48,116),(43,118)],s)
 return im
def dress(key,hex):
 im=blank();d=D(im);o,s,c,h,hi=shades(hex);white=rgb('#f7f2e5');dark=(92,78,71);shade=(213,207,199)
 if key=='cassock':body=rgb('#2b2730');outline=(41,28,29);shadow=(38,34,40);hem=121
 else:body=white;outline=dark;shadow=shade;hem=104
 if key=='angel-dress':
  # Wings are behind the gown, drawn with feather columns not a flat image.
  for mirror in [False,True]:
   tr=lambda p:(71-p[0],p[1]) if mirror else p
   poly(d,[tr(p) for p in [(28,57),(21,52),(15,51),(10,54),(6,59),(4,66),(3,72),(0,77),(4,79),(9,76),(12,79),(16,74),(20,75),(23,69),(28,65)]],white,dark)
   for j in range(4):line(d,[tr(p) for p in [(15+j*2,55+j),(12+j*2,61+j),(8+j*3,72+j%2)]],shade,2)
   line(d,[tr(p) for p in [(10,57),(7,64),(5,71)]],(255,255,246))
  hem=104
 pts=[(26,52),(29,53),(36,55),(43,53),(46,52),(52,55),(57,61),(62,72),(57,75),(51,73),(50,69),(54,hem-2),(48,hem),(24,hem),(18,hem-2),(22,69),(21,73),(15,75),(10,72),(15,61),(20,55)]
 if key=='cassock':pts=[(26,52),(30,53),(42,53),(46,52),(52,55),(57,61),(60,72),(53,75),(49,73),(51,120),(21,120),(23,73),(19,75),(12,72),(15,61),(20,55)]
 poly(d,pts,body,outline)
 poly(d,[(22,61),(23,74),(20,hem-3),(24,hem-1),(27,hem-1),(26,77),(28,61)],shadow)
 poly(d,[(50,61),(49,74),(52,hem-3),(48,hem-1),(45,hem-1),(46,77),(44,61)],shadow)
 if key=='cassock':
  box(d,(30,52,42,55),shadow,outline);box(d,(33,52,39,55),white,outline);line(d,[(36,57),(36,119)],(22,21,25))
  for y in range(61,119,8):box(d,(35,y,36,y),c)
 elif key=='altar-robe':
  poly(d,[(26,52),(31,54),(36,55),(41,54),(46,52),(55,58),(49,65),(36,74),(23,65),(17,58)],c,o)
  line(d,[(36,57),(36,68)],white);line(d,[(33,61),(39,61)],white);line(d,[(33,58),(39,67)],white);line(d,[(39,58),(33,67)],white)
 else:
  poly(d,[(27,52),(30,54),(36,56),(42,54),(45,52),(46,55),(41,59),(36,60),(31,59),(26,55)],white,dark)
  line(d,[(31,62),(30,83),(29,102)],shade);line(d,[(41,62),(42,83),(43,102)],shade)
 return im
def shoes(key,hex):
 o,s,c,h,hi=shades(hex);im=blank();d=D(im)
 for mir in (False,True):
  tr=lambda p:(71-p[0],p[1]) if mir else p
  if key=='boots':pts=[(20,111),(31,111),(32,118),(33,122),(32,123),(17,123),(16,121),(16,117),(20,115)]
  else:pts=[(21,116),(30,115),(31,118),(33,120),(32,123),(17,123),(16,121),(17,118)]
  poly(d,[tr(p) for p in pts],c,o);line(d,[tr(p) for p in [(17,121),(32,121)]],s if key=='loafers' else h)
  if key=='sneakers':
   line(d,[tr(p) for p in [(23,117),(28,117),(29,118)]],hi);line(d,[tr(p) for p in [(22,119),(29,119)]],hi);line(d,[tr(p) for p in [(17,122),(32,122)]],(232,225,213))
  elif key=='loafers':line(d,[tr(p) for p in [(21,118),(30,118)]],h)
  else:line(d,[tr(p) for p in [(21,114),(30,114)]],h)
 return im
def face(key):
 im=blank();d=D(im)
 if key=='blush':
  for x in (21,51):
   ellipse(d,(x-4,40,x+4,44),(235,150,147));line(d,[(x-2,41),(x+2,41)],(246,169,158))
 else:
  # Paint exactly over the approved eyes, not the whole face.
  for x in (24,48):
   poly(d,[(x-7,28),(x+7,28),(x+8,32),(x+5,40),(x-5,40),(x-8,32)],(255,208,177))
   poly(d,[(x-6,31),(x-3,29),(x+3,29),(x+6,31),(x+4,36),(x+2,39),(x-2,39),(x-4,37)],(69,42,33))
   line(d,[(x-6,31),(x-9,29),(x-7,33)],(69,42,33));box(d,(x-1,31,x+1,33),(255,249,231))
 return im
def accessory(key,hex):
 im=blank();d=D(im);o,s,c,h,hi=shades(hex)
 if key=='cross-necklace':
  line(d,[(24,54),(26,58),(30,61),(36,65),(42,61),(46,58),(48,54)],(77,50,38))
  poly(d,[(34,64),(38,64),(38,68),(42,68),(42,71),(38,71),(38,78),(34,78),(34,71),(30,71),(30,68),(34,68)],c,o)
  line(d,[(36,66),(36,76)],h)
 else:
  poly(d,[(21,51),(25,51),(31,54),(38,54),(44,53),(49,51),(52,53),(51,60),(47,63),(50,80),(47,83),(44,82),(42,83),(39,81),(39,63),(30,63),(24,61),(20,57)],c,o)
  overlay=blank();od=D(overlay)
  for x in range(18,55,7):line(od,[(x,49),(x,84)],h,2)
  for y in range(53,85,7):line(od,[(18,y),(55,y)],h,2)
  clip_overlay(im,overlay)
  line(d,[(22,58),(29,61),(39,61),(47,59)],s);line(d,[(41,63),(44,66),(45,80)],s)
  for x in (40,42,44,47,49):line(d,[(x,80),(x,83)],o)
 return im
def santa():
 im=blank();d=D(im);o=(86,42,38);red=(162,32,40);shadow=(116,28,34);highlight=(211,57,56);white=(248,243,220);shade=(208,200,181);black=(51,41,40)
 # Full coat, trousers, aligned boots. Hair may be worn underneath.
 poly(d,[(26,52),(46,52),(55,55),(61,65),(64,76),(63,81),(57,83),(52,79),(51,89),(21,89),(20,79),(15,83),(9,81),(8,76),(11,65),(17,55)],red,o)
 poly(d,[(21,89),(51,89),(51,114),(39,114),(36,101),(33,114),(21,114)],red,o)
 line(d,[(22,92),(22,112)],shadow,2);line(d,[(50,92),(50,112)],shadow,2);line(d,[(18,60),(13,71)],highlight,2);line(d,[(54,60),(59,71)],highlight,2)
 for x in (21,39):
  box(d,(x,108,x+11,112),white,o);poly(d,[(x,113),(x+11,113),(x+11,123),(x-2,123),(x-2,118)],black,o)
 box(d,(21,82,51,88),white,o);box(d,(34,57,38,82),white,o);box(d,(20,75,52,79),black,o);box(d,(32,73,40,81),(206,161,69),o);box(d,(34,75,38,79),black)
 poly(d,[(9,76),(18,76),(20,80),(16,83),(9,81)],white,o);poly(d,[(53,76),(62,76),(63,81),(57,83),(52,80)],white,o)
 # Sleeves/collar and beard sit directly on the neck, no patch.
 poly(d,[(14,36),(20,39),(25,39),(28,38),(36,40),(44,38),(47,39),(52,39),(58,36),(56,44),(50,51),(42,56),(36,57),(30,56),(22,51),(16,44)],white,o)
 line(d,[(21,43),(26,46),(31,44),(36,46),(41,44),(46,46),(51,43)],shade)
 # Hat covers crown with a folded point and pom.
 poly(d,[(8,21),(11,14),(17,8),(25,4),(40,2),(52,4),(60,9),(66,17),(65,22),(54,18),(42,14),(29,14),(18,18)],red,o)
 poly(d,[(15,12),(25,6),(37,4),(48,6),(39,7),(28,9),(20,13)],highlight)
 poly(d,[(8,19),(17,15),(29,13),(42,13),(54,15),(64,18),(65,23),(62,26),(52,22),(40,20),(28,20),(16,23),(9,25),(6,23)],white,o)
 ellipse(d,(60,17,70,27),white,o)
 return im
def reindeer():
 im=blank();d=D(im);o=(77,42,30);c=(149,95,64);s=(115,69,47);h=(188,137,95);cream=(245,211,168);red=(190,41,42)
 poly(d,[(25,51),(47,51),(55,56),(62,69),(64,80),(61,85),(54,84),(51,80),(51,108),(52,117),(50,123),(39,123),(36,110),(33,123),(22,123),(20,117),(21,108),(21,80),(18,84),(11,85),(8,80),(10,69),(17,56)],c,o)
 ellipse(d,(24,58,48,94),cream,o);line(d,[(18,61),(13,72),(12,80)],h,2);line(d,[(54,61),(59,72),(60,80)],s,2);line(d,[(23,97),(23,114),(25,120)],s,2);line(d,[(49,97),(49,114),(47,120)],s,2)
 # A hood with true transparent face opening. Antlers and ears are distinct pixel clusters.
 hood=blank();hd=D(hood)
 poly(hd,[(11,26),(9,19),(13,13),(20,10),(25,7),(46,7),(52,10),(59,13),(63,19),(61,26),(61,42),(54,49),(46,53),(25,53),(17,49),(10,42)],c,o)
 hd.polygon([(17,29),(20,23),(26,20),(45,20),(52,23),(55,29),(55,37),(51,43),(44,47),(27,47),(20,43),(17,37)],fill=(0,0,0,0))
 line(hd,[(17,29),(20,23),(26,20),(45,20),(52,23),(55,29),(55,37),(51,43),(44,47),(27,47),(20,43),(17,37),(17,29)],o)
 for mir in (False,True):
  tr=lambda p:(71-p[0],p[1]) if mir else p
  poly(hd,[tr(p) for p in [(15,16),(12,12),(9,11),(8,6),(11,3),(13,7),(15,8),(15,3),(18,1),(20,3),(19,9),(23,11),(20,16)]],s,o)
  poly(hd,[tr(p) for p in [(12,18),(4,16),(1,20),(5,24),(12,23),(16,21)]],h,o)
 ellipse(hd,(31,11,41,20),red,o);box(hd,(33,13,35,14),(239,113,103))
 im.alpha_composite(hood);return im
def default_icon(key):
 im=blank();d=D(im);o=(69,43,32)
 if key=='bald' or key in ('blush','eyes'):
  poly(d,[(24,2),(47,2),(57,9),(62,18),(62,30),(65,31),(65,38),(59,42),(54,47),(44,50),(27,50),(17,47),(12,42),(7,38),(7,31),(10,30),(10,18),(15,9)],(255,206,176),o)
 elif key=='tank':
  poly(d,[(23,52),(28,52),(29,57),(33,60),(39,60),(43,57),(44,52),(49,52),(49,62),(52,84),(50,89),(22,89),(20,84),(23,62)],(248,247,240),o);line(d,[(23,86),(49,86)],(212,207,199))
 elif key=='shorts':
  poly(d,[(21,88),(51,88),(54,103),(39,103),(36,94),(33,103),(18,103)],(75,55,44),o)
 else:
  line(d,[(23,50),(49,76)],(139,119,99),2);line(d,[(49,50),(23,76)],(139,119,99),2)
 return im
# Create eight-category tabs as authored pixel symbols, consistent with the wood shop.
def tab_icon(k):
 im=blank();d=D(im);ink=(113,86,61)
 if k==109:poly(d,[(18,80),(18,55),(24,55),(24,48),(32,48),(32,43),(40,43),(40,48),(48,48),(48,55),(54,55),(54,80),(44,80),(44,61),(39,61),(39,52),(33,52),(33,61),(28,61),(28,80)],None,ink)
 elif k==110:poly(d,[(28,46),(32,50),(40,50),(44,46),(54,51),(57,60),(45,63),(45,81),(27,81),(27,63),(15,60),(18,51)],None,ink)
 elif k==111:poly(d,[(20,46),(52,46),(54,60),(54,80),(40,80),(36,66),(32,80),(18,80),(18,60)],None,ink);line(d,[(20,55),(52,55)],ink,2)
 elif k==112:poly(d,[(29,45),(34,45),(34,57),(38,57),(38,45),(43,45),(43,60),(57,80),(15,80),(29,60)],None,ink)
 elif k==113:poly(d,[(22,50),(39,50),(40,61),(48,67),(58,70),(58,78),(18,78),(18,60)],None,ink);line(d,[(19,72),(57,72)],ink,2)
 elif k==114:ellipse(d,(18,54,54,82),None,ink);poly(d,[(28,54),(28,45),(44,45),(44,54)],None,ink);line(d,[(29,68),(43,68)],ink,2)
 else:
  for x,y in [(21,47),(41,47),(21,67),(41,67)]:box(d,(x,y,x+11,y+11),None,ink)
 return im
# Fine material shading at the physical pixel resolution. Keep original anchors and pure transparency.
Y,X=np.mgrid[:H,:W].astype(float)
def pixel_finish(im,slot,key,hex=None,back=False):
 a=np.array(im,dtype=np.uint8);mask=a[:,:,3]>0
 if not mask.any():return im
 c=a[:,:,:3].astype(float);dist=distance_transform_edt(mask);inside=dist>1.45
 base=np.array(rgb(hex),dtype=float) if hex else None
 lum=c@np.array([.299,.587,.114])
 def bands(x,step):return np.round(x/step)*step
 if slot=='hair':
  o,sh,mid,hi,hi2=shades(hex)
  mid=np.array(mid,dtype=float);outline=np.array(o,dtype=float)
  # Continuous flowing strands with several narrow highlight clusters; retain the hand-authored lock silhouettes.
  if back:
   if 'wave' in key:
    phase=(X+4.2*np.sin(Y*.13)+2.0*np.sin(Y*.235))/2.8
   elif 'pony' in key:phase=(X+3.7*np.sin(Y*.065))/3.3
   else:phase=(X+1.25*np.sin(Y*.071))/3.1
   stripe=np.cos(phase)*4.8+np.cos(phase*.47+Y*.04)*3
   light=9*np.sin(Y*.084+X*.031)+8*np.cos(Y*.04-X*.023)
  else:
   angle=np.arctan2(X-72,np.maximum(Y+20,1));r=np.hypot((X-72)*.72,Y-16)
   phase=angle*52+1.35*np.sin(r*.105+angle*2)
   stripe=4.5*np.cos(phase)+2.5*np.cos(phase*.46)
   # Broad curved crown reflection, asymmetric so it reads like hair rather than a flat helmet.
   bandY=20+.0048*(X-62)**2
   light=17*np.exp(-((Y-bandY)/11)**2) - 13*np.clip((Y-40)/30,0,1)
   light+=5*np.exp(-((X-41)/23)**2)
  brush=np.clip(.52*c+.48*mid+bands((stripe+light),2)[:,:,None],0,255)
  brush=brush*(.94+.06*np.minimum(dist/5,1)[:,:,None])
  outline_mask=(dist<=1.42)|(lum<np.dot(outline,[.299,.587,.114])+7)
  c[inside&~outline_mask]=brush[inside&~outline_mask]
  # Keep an intentional neutral or deep brown contour, not a white halo.
  c[mask&(dist<=1.1)]=outline
 elif slot in ('top','bottom','dress','shoes','accessory','costume'):
  # Material-specific folds and fine reflectance without moving any silhouette or seam.
  if key=='puffer':
   # Each quilted pad has its own soft highlight, dark stitch and fuller middle.
   panel=np.mod(Y-118,16)
   light=10*np.sin(np.pi*np.clip(panel/16,0,1))-6*np.exp(-((panel-14)/2.3)**2)
   torso=7*np.exp(-((X-70)/23)**2)
  elif key in ('hoodie','logo-hood','knit','jacket'):
   torso=8*np.exp(-((X-64)/21)**2);light=-5*np.cos(X*.21+Y*.035)+3*np.sin(Y*.093)
  elif slot=='bottom':
   # Two separate legs fall differently, with folds across each knee.
   center=np.where(X<72,54.,90.)
   torso=8*np.exp(-((X-center)/12)**2)
   light=-5*np.sin((X-center)*.28+Y*.085)-4*np.exp(-((Y-217)/7)**2)
  elif slot=='dress':
   torso=6*np.exp(-((X-67)/29)**2);light=-7*np.cos((X-72)*.195+(Y-129)*.018)
  elif slot=='shoes':
   torso=5*np.exp(-((X-72)/32)**2);light=8*np.exp(-((Y-232)/4.0)**2)-2
  elif slot=='accessory':
   torso=4*np.exp(-((X-72)/18)**2);light=4*np.cos(Y*.19+X*.04)
  else:
   torso=7*np.exp(-((X-66)/27)**2);light=-4*np.cos(X*.15+Y*.07)+4*np.sin(Y*.13)
  amount=bands(light+torso-5,2)*(0.66+0.34*np.minimum(dist/4,1))
  # Don't modify dark tailoring lines, eye openings, or metallic buckle outlines.
  active=inside&(lum>64)
  c[active]=np.clip(c+amount[:,:,None],0,255)[active]
 elif slot=='base':
  # Skin has a soft peach centre with warm shadows at sides, lower cheeks, neck and limbs.
  skin=(c[:,:,0]>170)&(c[:,:,0]-c[:,:,1]>12)&(c[:,:,1]-c[:,:,2]>6)&inside
  face=(Y<100)
  shine=9*np.exp(-((X-69)/29)**2-((Y-43)/35)**2)
  edge=8*np.clip((X-72)**2/3600,0,1)+5*np.clip((Y-68)/32,0,1)
  rosy=6*np.exp(-((Y-81)/11)**2)*(np.exp(-((X-37)/12)**2)+np.exp(-((X-109)/12)**2))
  faceRGB=np.stack([255+shine*.15-edge*.24,209+shine*.9-edge*1.55-rosy,178+shine*1.07-edge*1.1-rosy*.25],axis=-1)
  # Very small anchor-specific shadows distinguish the ears and lower jaw.
  ear=(X<26)|(X>118)
  faceRGB[ear]-=np.array([3,9,9])
  c[skin&face]=bands(faceRGB,2)[skin&face]
  arms=skin&~face
  shade=7*np.sin(X*.19)-5*np.sin(Y*.07)
  c[arms]=np.clip(c+bands(shade,2)[:,:,None],0,255)[arms]
  # Cotton tank and brown shorts get slight woven-volume shading.
  neutral=(np.max(c,axis=2)-np.min(c,axis=2)<26)&(lum>175)&(Y>102)&inside
  c[neutral]=np.clip(c+bands(6*np.cos((X-70)*.055)-3,2)[:,:,None],0,255)[neutral]
 a[:,:,:3]=np.clip(c,0,255).astype('uint8')
 result=Image.fromarray(a,'RGBA')
 if key=='puffer':
  dt=ImageDraw.Draw(result)
  # A narrow raised seam on each quilt, zipper pull and inset pockets.
  tint=tuple(int(x) for x in np.clip(np.array(rgb(hex))*.80+np.array([65,50,40])*.20,0,255))
  high=tuple(int(x) for x in np.clip(np.array(rgb(hex))*.77+np.array([255,253,245])*.23,0,255))
  for yy in (129,145,161):
   dt.line([(44,yy-1),(53,yy+1),(63,yy+2),(68,yy+2)],fill=tint,width=1)
   dt.line([(76,yy+2),(86,yy+2),(94,yy+1),(101,yy-1)],fill=tint,width=1)
  for xx in (47,91):
   dt.line([(xx,153),(xx+(-5 if xx>70 else 5),160)],fill=tint,width=2)
  dt.line([(72,125),(72,174)],fill=(105,102,94),width=1)
  dt.rectangle((70,124,74,129),fill=tint);dt.line((71,125,73,125),fill=high,width=1)
 return result
def bezier_path(start,segments):
 pts=[start];p0=start
 for c1,c2,p3 in segments:
  n=max(5,math.ceil(math.hypot(p3[0]-p0[0],p3[1]-p0[1])*.75))
  for k in range(1,n+1):
   t=k/n;u=1-t
   pts.append((round(u**3*p0[0]+3*u*u*t*c1[0]+3*u*t*t*c2[0]+t**3*p3[0]),round(u**3*p0[1]+3*u*u*t*c1[1]+3*u*t*t*c2[1]+t**3*p3[1])))
  p0=p3
 return pts
def fine_face(im):
 # Draw a smooth yet integer-pixel stepped rounded head, matching the approved anatomical anchors.
 a=im.copy();d=ImageDraw.Draw(a);d.rectangle((0,0,143,99),fill=(0,0,0,0))
 edge=(79,48,37);skin=(255,211,181);skinShadow=(239,169,148)
 head=bezier_path((50,3),[((65,1),(80,1),(94,3)),((108,5),(119,15),(122,32)),((124,42),(124,54),(123,63)),((123,81),(109,94),(92,98)),((81,100),(62,100),(51,98)),((33,95),(21,81),(21,63)),((18,53),(20,41),(21,32)),((24,15),(35,5),(50,3))])
 # Ears have their own cartilage and shaded inset.
 for sx in (0,1):
  m=Image.new('RGBA',(144,248));md=ImageDraw.Draw(m)
  ear=bezier_path((22,62),[((16,58),(11,61),(11,68)),((11,76),(15,84),(23,85)),((29,86),(31,79),(30,72)),((29,67),(25,62),(22,62))])
  md.polygon(ear,fill=skin);md.line(ear+[ear[0]],fill=edge,width=2)
  md.line([(21,66),(17,65),(16,69),(17,76),(21,79)],fill=skinShadow,width=3)
  md.line([(18,65),(16,68)],fill=(255,222,191),width=1)
  if sx:m=m.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
  a.alpha_composite(m)
 # Solid skin alpha with warm, subtle quantized gradients and an inward contour.
 mask=Image.new('L',(144,248));ImageDraw.Draw(mask).polygon(head,fill=255)
 m=np.array(mask)>0;dist=distance_transform_edt(m)
 cx=((X-69)/48)**2+((Y-46)/52)**2
 soft=np.exp(-cx*1.8);rim=np.clip((10-dist)/10,0,1)
 blush=6*np.exp(-((Y-81)/11)**2)*(np.exp(-((X-38)/12)**2)+np.exp(-((X-108)/12)**2))
 light=6*np.exp(-((X-56)/33)**2-((Y-27)/27)**2)
 col=np.stack([254+soft-light*.05-rim*10,208+soft*9+light*.55-rim*24-blush,178+soft*10+light-rim*19-blush*.2],axis=-1)
 col=np.clip(np.round(col/2)*2,0,255).astype('uint8')
 col[dist<=1.5]=edge
 h=Image.fromarray(np.dstack([col,m.astype('uint8')*255]),'RGBA')
 a.alpha_composite(h);d=ImageDraw.Draw(a)
 # Original curved brows and small, deep-brown oval eyes with distinct iris and glint pixels.
 for x in (48,96):
  if x<72:
   d.line([(x-14,52),(x-12,48),(x-6,46),(x+10,47)],fill=(103,63,45),width=3)
  else:
   d.line([(x-10,47),(x+6,46),(x+12,48),(x+14,52)],fill=(103,63,45),width=3)
  eye=bezier_path((x-9,62),[((x-7,57),(x-2,57),(x+4,58)),((x+9,59),(x+10,65),(x+8,71)),((x+6,77),(x+2,79),(x-1,78)),((x-6,77),(x-9,71),(x-9,62))])
  d.polygon(eye,fill=(74,43,31));d.line([(x-16,65),(x-12,61),(x-8,59),(x-3,58),(x+5,59),(x+11,63)],fill=(67,40,29),width=2)
  d.ellipse((x-6,61,x+5,76),fill=(68,40,28))
  d.arc((x-6,62,x+5,77),0,155,fill=(124,77,54),width=1)
  d.rectangle((x+1,62,x+4,65),fill=(255,247,227));d.point((x+4,66),fill=(232,197,157));d.point((x-4,75),fill=(173,114,77))
 # Little dimpled smile; small warm nose, no heavy cartoon lines.
 d.line([(61,85),(63,85),(65,88),(69,89),(76,89),(80,88),(82,85)],fill=(90,51,37),width=2)
 d.point((72,79),fill=(229,171,143))
 return a
groups=json.load(open('village-wardrobe-manifest.json'));extra=json.load(open('village-wardrobe-extra.json'));groups+=extra['groups'];layers=[blank() for i in range(129)];rear=[blank() for i in range(129)];icons=[blank() for i in range(142)]
for g in groups:
 k=g['key'];slot=g['slot']
 if g.get('basic'):icons[g['icon']]=default_icon(k);continue
 for v in g['variants']:
  if slot=='hair':
   back,im=hair(k,v['hex']);back=pixel_finish(back,slot,k,v['hex'],True);im=pixel_finish(im,slot,k,v['hex']);rear[v['layer']]=back;icon=back.copy();icon.alpha_composite(im)
  elif slot=='top':im=pixel_finish(bodytop(k,v['hex']),slot,k,v['hex']);icon=im
  elif slot=='bottom':im=pixel_finish(bottom(k,v['hex']),slot,k,v['hex']);icon=im
  elif slot=='dress':im=pixel_finish(dress(k,v['hex']),slot,k,v['hex']);icon=im
  elif slot=='shoes':im=pixel_finish(shoes(k,v['hex']),slot,k,v['hex']);icon=im
  elif slot in ('blush','eyes'):im=face(k);icon=default_icon(k);icon.alpha_composite(im)
  else:im=pixel_finish(accessory(k,v['hex']),slot,k,v['hex']);icon=im
  layers[v['layer']]=im;icons[v['icon']]=icon
for i in range(109,116):icons[i]=tab_icon(i)
for key,v in extra['seasonal'].items():
 im=pixel_finish(santa() if key.endswith('santa') else reindeer(),'costume',key);layers[v['layer']]=im;icons[v['icon']]=im
def sheet(arr,tile,cols,file,isicon=False):
 w,h=tile;out=Image.new('RGBA',(w*cols,h*((len(arr)+cols-1)//cols)))
 for i,im in enumerate(arr):
  if isicon:
   bounds=im.getbbox()
   if not bounds:continue
   im=im.crop(bounds);factor=min(88/im.width,88/im.height);im=im.resize((max(1,round(im.width*factor)),max(1,round(im.height*factor))),Image.Resampling.LANCZOS)
  else:assert im.size==(144,248)
  out.paste(im,((i%cols)*w+(w-im.width)//2,(i//cols)*h+(h-im.height)//2))
 out.save(file,lossless=True,method=5)
sheet(layers,(144,248),8,'village-pixel-items.webp');sheet(rear[:66],(144,248),8,'village-pixel-hair-back.webp');sheet(icons,(100,100),8,'village-pixel-icons.webp',True)
print('Drawn:',len(layers),'worn layers, 66 back-hair layers,',len(icons),'icons')
# The same hand-drawn base grid is used for every role except the separately approved priest.
def base_sprite():
 im=blank();d=D(im);o=(73,45,32);skin=(255,211,179);shade=(238,174,146);light=(255,214,183);warm=(247,192,161)
 # Feet and legs: original stance, with straight legs and bare square feet.
 for x in (20,39):
  poly(d,[(x+1,101),(x+13,101),(x+13,122),(x,122),(x,119),(x+2,117)],skin,o)
  box(d,(x+1,105,x+2,117),warm);box(d,(x+12,106,x+12,118),shade)
  line(d,[(x+2,121),(x+12,121)],warm)
 # Arms, torso and neck.
 poly(d,[(29,47),(42,47),(43,52),(49,53),(54,57),(58,63),(61,71),(63,79),(63,84),(60,88),(56,90),(50,88),(48,85),(23,85),(21,88),(15,90),(11,88),(8,84),(8,79),(10,71),(13,63),(17,57),(22,53),(28,52)],skin,o)
 poly(d,[(11,80),(13,84),(17,87),(21,86),(20,89),(15,89),(9,85)],warm)
 poly(d,[(60,80),(58,84),(54,87),(50,86),(51,89),(56,89),(62,85)],warm)
 line(d,[(13,66),(11,72),(10,79)],warm,2);line(d,[(58,66),(60,72),(61,79)],warm,2)
 box(d,(29,49,42,54),shade);box(d,(30,52,41,54),skin)
 # Original basic dark brown shorts.
 poly(d,[(21,87),(51,87),(53,103),(39,103),(36,96),(35,96),(32,103),(19,103)],(69,52,46),o)
 poly(d,[(22,89),(33,89),(34,94),(30,101),(21,101)],(80,61,55))
 poly(d,[(37,89),(50,89),(51,101),(41,101),(38,95)],(78,59,53))
 line(d,[(21,89),(51,89)],(98,73,64));line(d,[(35,91),(35,96)],(49,36,31))
 # Plain white sleeveless undershirt, strap and neckline positions remain fixed.
 poly(d,[(22,52),(28,52),(29,56),(33,59),(39,59),(43,56),(44,52),(50,53),(49,62),(49,69),(51,82),(50,88),(22,88),(20,82),(22,69),(22,61)],(250,249,244),o)
 line(d,[(23,60),(23,67),(22,77),(23,84)],(228,224,220));line(d,[(48,60),(48,68),(49,81),(48,84)],(218,215,214));line(d,[(23,85),(49,85)],(212,207,205))
 # The approved rounded bald head, ears, soft cheek shading, and little smile.
 poly(d,[(10,30),(7,30),(6,33),(6,39),(9,42),(13,43),(16,39),(16,33)],skin,o)
 poly(d,[(61,30),(64,30),(65,33),(65,39),(62,42),(58,43),(55,39),(55,33)],skin,o)
 poly(d,[(9,32),(12,33),(13,37),(12,40),(10,39),(9,37)],shade)
 poly(d,[(62,32),(59,33),(58,37),(59,40),(61,39),(62,37)],shade)
 head=[(25,1),(47,1),(47,3),(53,3),(53,5),(57,5),(57,8),(60,8),(60,12),(62,12),(62,19),(63,19),(63,30),(61,30),(61,39),(58,39),(58,43),(54,43),(54,46),(48,46),(48,49),(23,49),(23,47),(18,47),(18,44),(14,44),(14,41),(11,41),(11,34),(10,34),(10,16),(12,16),(12,11),(15,11),(15,7),(19,7),(19,4),(25,4)]
 poly(d,head,skin,o)
 # Hand-placed warm contour bands, not anti-aliased raster background.
 poly(d,[(25,3),(46,3),(51,5),(55,7),(58,10),(60,14),(61,22),(59,21),(57,15),(52,10),(44,6),(28,6),(20,9),(15,15),(14,23),(12,27),(12,17),(14,11),(19,6)],warm)
 poly(d,[(13,25),(15,21),(16,35),(19,42),(25,45),(34,47),(25,47),(18,44),(15,40),(13,35)],warm)
 poly(d,[(59,25),(57,21),(56,35),(53,42),(47,45),(38,47),(47,47),(54,44),(57,40),(59,35)],warm)
 poly(d,[(24,7),(45,7),(51,11),(54,17),(55,22),(53,25),(18,25),(17,20),(20,13)],light)
 # Pixel eyebrows and eyes, matching the original face.
 line(d,[(17,25),(19,25),(19,23),(29,23),(29,24)],(76,47,31),1)
 line(d,[(42,24),(42,23),(52,23),(52,25),(54,25)],(76,47,31),1)
 for x in (24,48):
  poly(d,[(x-4,30),(x-2,28),(x+3,28),(x+5,30),(x+5,35),(x+3,38),(x+1,39),(x-2,38),(x-3,36),(x-4,33)],(66,40,29))
  line(d,[(x-8,32),(x-6,30),(x-3,29),(x+4,29),(x+7,32)],(66,40,29))
  box(d,(x+1,31,x+2,32),(255,249,228))
  box(d,(x-1,37,x+1,38),(109,72,51))
 line(d,[(30,41),(31,41),(31,43),(33,44),(39,44),(41,42),(41,41)],(81,47,33))
 return im
base=fine_face(pixel_finish(base_sprite(),'base','base'))
base.save('village-pixel-base.png')
ba=Image.new('RGBA',(576,248))
for i in range(4):ba.paste(base,(i*144,0))
ba.save('village-pixel-base-atlas.png')

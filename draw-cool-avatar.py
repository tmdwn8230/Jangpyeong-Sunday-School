"""Original layered SD artwork for Jangpyeong Sunday School.
Coordinates use a 144 x 248 logical canvas. Rendered at 4x then reduced to 2x.
No reference photograph, screenshot, or flattened avatar is used."""
from PIL import Image, ImageDraw
import numpy as np
from pathlib import Path
import math
S=4; W,H=144,248
O='#3F3A47'; SK='#FCE7E3'; SS='#E6C9CC'; BL='#F5B7C5'
HA='#5D535E'; HH='#7E7282'; HS='#413942'; WH='#F4F6FA'; WS='#D8DFEA'
def rgba(c):return tuple(bytes.fromhex(c.strip('#')))+(255,)
def blank():return Image.new('RGBA',(W*S,H*S))
def pts(a):return [(round(x*S),round(y*S)) for x,y in a]
def bez(start,*curves):
 p=[start]
 for seg in curves:
  a=p[-1]
  if len(seg)==2:p.append(seg);continue
  x1,y1,x2,y2,x3,y3=seg
  for i in range(1,19):
   t=i/18;u=1-t;p.append((u**3*a[0]+3*u*u*t*x1+3*u*t*t*x2+t**3*x3,u**3*a[1]+3*u*u*t*y1+3*u*t*t*y2+t**3*y3))
 return p
def path(im,p,fill,stroke=O,width=1.35,shade=None):
 d=ImageDraw.Draw(im)
 if shade:
  mask=Image.new('L',im.size);ImageDraw.Draw(mask).polygon(pts(p),fill=255)
  arr=np.zeros((H*S,W*S,4),np.uint8);y,x=np.mgrid[:H*S,:W*S]/S
  c=np.array(rgba(fill)[:3]);sh=np.array(rgba(shade)[:3]);q=np.clip(.68*((x-68)/73)**2+.22*(y/H),0,.85)
  # light from top-left, soft cooler edges
  q=np.clip(q+.09*np.sin((x+y)*.032),0,1)
  arr[:,:,:3]=np.clip(c[None,None,:]*(1-q[:,:,None])+sh[None,None,:]*q[:,:,None],0,255).astype('uint8');arr[:,:,3]=np.array(mask)
  im.alpha_composite(Image.fromarray(arr))
 else:d.polygon(pts(p),fill=fill)
 if stroke:ImageDraw.Draw(im).line(pts(p+[p[0]]),fill=stroke,width=round(width*S),joint='curve')
def line(im,p,c=O,w=1.25):ImageDraw.Draw(im).line(pts(p),fill=c,width=max(1,round(w*S)),joint='curve')
def oval(im,x,y,a,b,c,ol=None,width=1.1):ImageDraw.Draw(im).ellipse((round((x-a)*S),round((y-b)*S),round((x+a)*S),round((y+b)*S)),fill=c,outline=ol,width=max(1,round(width*S)))
def mir(p):return [(144-x,y) for x,y in p]
def body():
 im=blank()
 # Separate legs with slightly turned toes.
 leg=bez((43,172),(40,186,41,207,41,224),(39,229,35,235,35,240),(39,244,51,244,64,241),(66,236,64,232,64,228),(64,214,66,194,66,179),(43,172))
 path(im,leg,SK,shade=SS);path(im,mir(leg),SK,shade=SS)
 torso=bez((58,94),(57,99,57,103,49,106),(40,108,33,110,29,117),(24,126,20,149,19,161),(16,171,20,177,28,178),(34,179,37,174,39,169),(41,177,46,179,53,179),(66,181,78,181,91,179),(99,179,103,176,105,169),(107,175,111,179,117,178),(125,177,128,171,125,161),(124,149,120,126,115,117),(111,110,104,108,95,106),(87,103,87,99,86,94),(58,94))
 path(im,torso,SK,shade=SS)
 line(im,bez((35,154),(32,159,31,169,28,170)),SS,1.2);line(im,mir(bez((35,154),(32,159,31,169,28,170))),SS,1.2)
 # neck shadow, drawn below head
 path(im,bez((58,96),(64,100,80,100,86,96),(85,100,86,104,84,107),(76,109,68,109,60,107),(58,96)),SS,None)
 for x in (16,128):
  oval(im,x,66,9,13,SK,O);oval(im,x,67,4.5,7,SS)
 # Head height 97 px = 39% of 248.
 p=bez((72,4),(40,3,23,12,20,33),(15,47,16,68,24,81),(35,94,52,100,72,100),(92,100,109,94,120,81),(128,68,129,47,124,33),(121,12,104,3,72,4))
 path(im,p,SK,shade=SS,width=1.55)
 path(im,bez((25,65),(30,79,42,90,54,93),(67,98,85,98,99,91),(109,86,116,80,120,70),(116,83,109,92,99,95),(84,101,62,101,44,95),(34,90,27,80,25,65)),SS,None)
 return im
def expression(kind,alt=False):
 im=blank()
 # delicate eyebrows and blush, separate from the skin.
 for x in (47,97):
  line(im,bez((x-8,47),(x-4,44,x+3,44,x+7,46)),HA,1.6)
  oval(im,x-7 if x<72 else x+7,77,7.5,3.3,BL)
  if kind in ('prayer','joy'):
   if kind=='prayer':p=bez((x-8,62),(x-4,68,x+4,68,x+8,62))
   else:p=bez((x-8,65),(x-5,57,x+4,57,x+8,65))
   line(im,p,O,2.15)
  else:
   # softly shaded irises, lashes and asymmetric catchlights
   oval(im,x,64,6.8 if not alt else 7.9,9.4,'#504654',O,1.4)
   oval(im,x,67,4.7,5.4,'#77677B')
   oval(im,x-2,60,2.6,2.8,'#FFFFFF');oval(im,x+2.3,68.4,1.3,1.4,'#DBD3E4')
   line(im,bez((x-9,61),(x-7,56,x+5,55,x+8,60)),O,1.9)
   if alt:line(im,[(x-8,59),(x-11,56)],O,1.4)
 if kind in ('joy','greeting'):
  path(im,bez((65,81),(69,82,75,82,79,80),(77,90,69,91,65,81)),'#805064',O,1)
  oval(im,72,86.4,3.2,1.6,'#F5B7C5')
 else:line(im,bez((66,82),(69,86,75,86,78,82)),O,1.65)
 return im
def hair(girl=False):
 back=blank();front=blank()
 if girl:
  p=bez((19,45),(13,16,34,2,72,2),(108,2,128,15,127,47),(129,70,126,94,133,110),(121,114,114,111,109,115),(95,116,91,108,87,108),(75,114,58,113,49,108),(45,114,27,117,13,111),(20,93,15,70,19,45))
  path(back,p,HA,shade=HS)
  for x in (25,32,112,119):line(back,bez((x,53),(x-3,75,x+3,98,x,108)),HH if x in (25,119) else HS,1.6)
 else:
  path(back,bez((19,36),(18,10,43,0,72,0),(101,0,126,13,124,39),(126,47,125,61,119,66),(115,42,108,20,72,20),(36,20,24,42,24,65),(18,58,17,45,19,36)),HA,shade=HS)
 top=bez((17,64),(10,40,16,19,31,9),(46,-1,66,1,73,2),(93,-3,119,9,127,28),(134,44,130,60,123,67))
 if girl:
  fringe=bez((123,67),(119,55,118,43,111,34),(108,28,102,23,97,20),(97,31,100,37,104,41),(94,40,88,33,84,27),(85,35,86,41,87,43),(78,41,75,35,73,28),(72,35,70,41,66,43),(66,37,66,31,65,28),(61,37,57,41,49,43),(53,36,53,30,52,25),(42,35,35,39,31,50),(27,56,25,63,23,72),(20,69,18,67,17,64))
 else:
  fringe=bez((123,67),(118,59,118,48,112,40),(103,43,97,38,89,32),(91,40,91,44,91,46),(80,43,75,35,70,31),(70,36,67,41,63,45),(63,40,61,35,58,31),(51,40,44,44,39,46),(40,40,43,34,43,32),(32,40,27,49,25,59),(24,65,21,68,17,64))
 path(front,top+fringe[1:],HA,shade=HS,width=1.5)
 # flowing, softly sculpted strand clusters.
 for p in [bez((24,33),(31,18,46,9,61,9),(48,15,38,23,31,35)),bez((68,9),(61,15,57,21,56,28)),bez((78,8),(90,10,107,17,116,28)),bez((31,42),(40,29,45,23,51,19)),bez((99,17),(110,26,118,42,121,53))]:
  line(front,p,HH,2.1)
 line(front,bez((76,5),(68,10,64,14,62,22)),HS,1.1)
 return back,front
def shirt():
 im=blank();p=bez((57,104),(61,110,66,113,72,113),(79,113,84,110,87,104),(99,107,108,109,114,116),(119,122,121,132,122,139),(114,143,106,145,101,144),(101,154,104,167,103,177),(94,181,50,181,41,177),(40,166,43,153,43,144),(36,145,28,143,22,139),(23,132,25,122,30,116),(36,109,45,107,57,104))
 path(im,p,WH,shade=WS)
 line(im,bez((58,105),(60,116,83,119,87,105)),WS,2.7)
 line(im,bez((43,131),(45,144,43,160,43,173)),WS,1.5);line(im,bez((101,131),(99,145,101,160,101,173)),WS,1.5)
 line(im,[(45,175),(99,175)],WS,1.7)
 return im
def shorts(girl):
 im=blank();base='#A2BCD9' if girl else '#9BA9BD';sh='#8298B5' if girl else '#77889F'
 p=bez((42,176),(53,178,91,178,102,176),(105,185,107,197,106,207),(96,209,85,209,77,207),(75,199,74,192,72,190),(70,192,69,199,67,207),(58,209,46,209,38,207),(37,197,39,185,42,176))
 path(im,p,base,shade=sh)
 line(im,[(43,181),(101,181)],sh,1.5);line(im,[(72,182),(72,190)],sh,1.4)
 for k in (False,True):
  q=bez((43,186),(48,192,53,193,58,193));line(im,mir(q) if k else q,sh,1.5)
 line(im,[(41,204),(65,205)],'#C1D0E0',1.1);line(im,[(79,205),(103,204)],'#C1D0E0',1.1)
 return im
def shoes(girl):
 im=blank()
 if girl:
  for x in (52,92):
   path(im,[(x-10,216),(x+10,216),(x+10,235),(x-10,235)],WH,O,.9,WS)
   line(im,[(x-9,219),(x+9,219)],'#B9C6DB',1.3)
 p=bez((42,231),(47,229,58,229,63,231),(64,235,66,239,65,243),(57,246,39,247,34,243),(33,239,37,233,42,231))
 for m in (False,True):
  path(im,mir(p) if m else p,WH,shade=WS)
  for q,c,w in [([(36,241),(64,241)],'#A9B7CB',1.65), ([(44,233),(55,233)],'#9BA9BD',1.2), ([(43,236),(56,236)],'#9BA9BD',1.2)]:
   line(im,mir(q) if m else q,c,w)
 return im
def sheet(items,out):
 # 8 columns x 2 rows; 288 x 496 physical tile.
 atlas=Image.new('RGBA',(8*W*2,math.ceil(len(items)/8)*H*2))
 for i,im in enumerate(items):atlas.paste(im.resize((W*2,H*2),Image.Resampling.LANCZOS),((i%8)*W*2,(i//8)*H*2))
 atlas.save(out,lossless=True,method=4)
b0,f0=hair();b1,f1=hair(True)
items=[body(),b0,f0,b1,f1,expression('smile'),expression('joy'),expression('prayer'),expression('greeting'),shirt(),shorts(False),shorts(True),shoes(False),shoes(True),expression('smile',True)]
sheet(items,'village-cool-base.webp')
# Verification preview, independent layers (no baked clothing).
im=Image.new('RGBA',(2*W*2,H*2),(243,240,250,255))
for j in range(2):
 c=blank()
 for i in ([1,0,5,10,9,12,2] if j==0 else [3,0,5,11,9,13,4]):c.alpha_composite(items[i])
 im.alpha_composite(c.resize((W*2,H*2),Image.Resampling.LANCZOS),(j*W*2,0))
im.save('cool-avatar-check.png')

/* Talent Village: original, layered 72×124 pixel characters.
   Hair behind body, legs/shoes, garments, neckline, face, front hair and fitted accessories.
   Each pose is painted at its native pixel size and enlarged without smoothing. */
(() => {
 'use strict';
 const W=72,H=124,cache=new Map();
 const skins={light:['#fff0d9','#f7ceb1','#e8aa93','#bc8271'],peach:['#ffdfc4','#efb792','#d9917a','#ad7160'],warm:['#f3cba6','#d9a17a','#b67b58','#93634c'],brown:['#d3a785','#b37d5c','#956044','#6d4638']};
 const hairs={brown:['#a3785a','#76513c','#50372f'],black:['#80717c','#4c414c','#332d37'],chestnut:['#c08c66','#925a42','#643b32'],blond:['#f7dfac','#d4b37a','#ac8658'],silver:['#f4eff4','#c8c3cc','#92909e'],lavender:['#e0c9ee','#ab8dc6','#7c638e'],pink:['#f5c2ce','#d395a8','#9d677d'],mint:['#d9f0d5','#91c6ad','#5c9786'],cocoa:['#c3a387','#906950','#674639']};
 const eyeColors={brown:'#6c4237',black:'#423640',purple:'#8b659f',blue:'#6597bc',green:'#648d75'};
 const adults={
  'purple-wave':{hairStyle:'long',hairColor:'lavender',glasses:'round',coat:'#b5a0d1',pants:'#7f708d'},
  'brown-bun':{hairStyle:'bun',hairColor:'brown',coat:'#d29c8f',pants:'#94766f',ribbon:true},
  'black-beret':{hairStyle:'long',hairColor:'black',coat:'#b2a8c1',pants:'#796e88',beret:true},
  'pink-braids':{hairStyle:'braids',hairColor:'pink',coat:'#e3aebf',pants:'#a18caf',ribbon:true},
  'black-hood':{hairStyle:'short',hairColor:'black',coat:'#a3a0b5',pants:'#817b96',hood:true},
  'blond-bow':{hairStyle:'long',hairColor:'blond',coat:'#bfcea4',pants:'#8ba79b',ribbon:true},
  'silver-headset':{hairStyle:'bob',hairColor:'silver',coat:'#afc9e0',pants:'#8099b1',headset:true}
 };
 const outline='#80645f',clothLine='#786474',deep='#584754';
 const defaultLook=(role,v={})=>({...{hairStyle:role==='priest'?'wavy-short':'short',hairColor:'brown',skin:'light',face:'round',eyeShape:'round',eyeColor:role==='priest'?'purple':'brown',glasses:role==='priest'?'round':'none',uniform:'trousers'},...v,...(adults[v.preset]||{}),...(role==='priest'?{}:v.fashion||{})});
 function draw(ctx,role,a,dir,frame){
  const [sl,skin,shade,skinLine]=skins[a.skin]||skins.light,[hi,hair,hd]=hairs[a.hairColor]||hairs.brown;
  const back=dir==='up',side=dir==='left'||dir==='right',priest=role==='priest',student=role==='student',season=a.seasonal||{},elf=season.outfit==='season-xmas-elf',santa=season.outfit==='season-xmas-santa';
  const top=elf?'elf':santa?'santa':priest?'cassock':(a.fashion?.top||student)?a.top||'uniform':'preset';
  const skirt=!priest&&((['skirt','plaid'].includes(a.uniform)&&!elf&&!santa)||['dress','ribbon-dress'].includes(top));
  const colors={lilac:'#c3addb',cream:'#e8dfcf',blue:'#a8c4df',rose:'#e6b4c2'},coat=priest?'#49434d':elf?'#91ad87':santa?'#c77979':top==='uniform'?'#818aaa':top==='preset'?(a.coat||'#beaacc'):(colors[a.topColor]||'#c3addb');
  const pants=a.uniform==='denim'?'#91adca':elf?'#879f7c':santa?'#a86268':priest?'#534b54':student?'#d9c1a1':a.pants||'#9a8ca5';
  const shoe={school:'#695463',sneaker:'#e7e1db',boots:'#a18168','high-top':'#f5eae1',ribbon:'#bd819a'}[a.shoes]||'#695463';
  const eye=eyeColors[a.eyeColor]||eyeColors.brown,step=frame===1?3:frame===3?-3:0,bob=frame===2?1:0;
  const rect=(x,y,w,h,c)=>{ctx.fillStyle=c;ctx.fillRect(x,y,w,h);};
  function ellipse(x,y,rx,ry,c,line=null,lw=1.15){ctx.beginPath();ctx.ellipse(x,y,rx,ry,0,0,Math.PI*2);if(c){ctx.fillStyle=c;ctx.fill();}if(line){ctx.strokeStyle=line;ctx.lineWidth=lw;ctx.stroke();}}
  function path(commands,c,line=null,lw=1.3){ctx.beginPath();for(const [k,...p] of commands){if(k==='M')ctx.moveTo(...p);else if(k==='L')ctx.lineTo(...p);else if(k==='Q')ctx.quadraticCurveTo(...p);else if(k==='C')ctx.bezierCurveTo(...p);else if(k==='Z')ctx.closePath();}if(c){ctx.fillStyle=c;ctx.fill();}if(line){ctx.strokeStyle=line;ctx.lineWidth=lw;ctx.lineJoin='round';ctx.lineCap='round';ctx.stroke();}}
  const stroke=(p,c,w=1.2)=>path(p,null,c,w);
  ctx.save();if(dir==='left'){ctx.translate(W,0);ctx.scale(-1,1);}ctx.translate(0,bob);
  // Back hair is behind neck and clothes, not pasted over a finished sprite.
  const long=['long','braids'].includes(a.hairStyle),bobHair=a.hairStyle==='bob';
  if(long||bobHair){
   const end=long?89:64;
   path([['M',12,29],['C',11,10,25,5,36,6],['C',52,4,62,16,62,31],['Q',61,49,64,59],['C',67,end-14,58,end+2,51,end-5],['Q',45,end+1,40,end-3],['Q',30,end+1,23,end-3],['Q',13,end+3,10,end-6],['C',5,end-13,13,52,12,29],['Z']],hair,hd);
   path([['M',16,26],['C',17,43,9,56,14,end-8],['Q',18,end-1,20,end-9],['C',15,end-23,23,47,21,28],['Z']],hi);
   path([['M',52,25],['C',47,45,59,53,55,end-9],['Q',59,end-1,60,end-10],['C',63,end-28,54,39,56,24],['Z']],hi);
   stroke([['M',17,51],['C',24,66,12,end-20,21,end-7]],hd,1);stroke([['M',55,48],['C',48,65,62,end-22,55,end-7]],hd,1);
  }
  // Legs and individual shoes: step offsets are applied BEFORE dressing.
  const leg=(x,dy)=>{
   path([['M',x,87],['L',x+12,87],['Q',x+13,103-dy,x+11,113-dy],['L',x,113-dy],['Q',x-1,102-dy,x,87],['Z']],skirt?skin:pants,skirt?skinLine:clothLine);
   rect(x+2,94,2,Math.max(0,14-dy),skirt?sl:a.uniform==='denim'?'#b9cfe1':'#ead5bb');
   if(a.uniform==='denim'&&!skirt)stroke([['M',x+10,94],['L',x+10,108-dy]],'#708fb2',1);
   if(a.shoes==='boots'||a.shoes==='high-top')path([['M',x,104-dy],['L',x+12,104-dy],['L',x+13,114-dy],['L',x,114-dy],['Z']],shoe,clothLine);
   path([['M',x,111-dy],['Q',x+7,109-dy,x+12,112-dy],['Q',x+16,114-dy,x+15,119-dy],['Q',x+8,121-dy,x-1,119-dy],['L',x-1,114-dy],['Z']],priest?'#534955':shoe,deep,1.1);
   stroke([['M',x+1,117-dy],['Q',x+8,118-dy,x+13,117-dy]],a.shoes==='sneaker'||a.shoes==='high-top'?'#fff6ec':'#b5a2a1',1.5);
   if(a.shoes==='ribbon'){ellipse(x+5,113-dy,2.8,1.7,'#f3c2d1');ellipse(x+10,113-dy,2.8,1.7,'#f3c2d1');ellipse(x+7.5,113-dy,1.1,1.3,'#a36882');}
   if(a.shoes==='high-top')for(let j=0;j<3;j++)rect(x+3,106+j*2-dy,6,1,'#d6bac0');
  };
  if(side){leg(25,Math.max(0,-step));leg(34,Math.max(0,step));}else{leg(22,Math.max(0,step));leg(38,Math.max(0,-step));}
  const sleeve=(x,y,tilt)=>{path([['M',x,y],['Q',x+6,y-3,x+10,y+2],['Q',x+14,y+12,x+11+tilt,y+25],['L',x+4+tilt,y+28],['Q',x-1,y+15,x,y],['Z']],coat,clothLine);ellipse(x+7+tilt,y+27,4.3,5,skin,skinLine,1);stroke([['M',x+3,y+25],['L',x+10+tilt,y+24]],top==='santa'||top==='elf'?'#fff2dd':'#9d8297',1.4);};
  sleeve(side?24:17,60,Math.max(0,step));if(!side)sleeve(44,60,Math.max(0,-step));
  // Main fitted torso and hem. Dress, puffer, cardigan, hoodie and uniform follow body silhouette.
  path([['M',27,54],['Q',36,51,45,54],['Q',49,57,50,64],['Q',48,77,51,87],['Q',49,93,36,93],['Q',23,93,21,87],['Q',24,75,22,64],['Q',22,58,27,54],['Z']],coat,clothLine,1.6);
  stroke([['M',25,65],['Q',27,80,25,86]],'#ffffff',1.3);stroke([['M',47,66],['Q',46,80,48,87]],'#9b8395',1.2);
  if(!back&&!side){
   if(top==='uniform'){path([['M',26,55],['L',36,63],['L',46,55],['L',41,77],['L',36,82],['L',31,77],['Z']],'#c5a988','#9a847c');path([['M',27,54],['L',36,61],['L',31,66],['L',24,58],['Z']],'#fff1e5',clothLine,1);path([['M',45,54],['L',36,61],['L',41,66],['L',48,58],['Z']],'#fff1e5',clothLine,1);path([['M',34,62],['L',38,62],['L',40,74],['L',36,78],['L',32,74],['Z']],'#c8846e',clothLine,0.8);}
   else if(top==='hoodie'){path([['M',25,56],['Q',29,50,36,55],['Q',43,50,47,56],['L',44,64],['Q',36,67,28,64],['Z']],'#c68eac',clothLine);stroke([['M',32,63],['L',32,74]],'#fff0e9');stroke([['M',40,63],['L',40,74]],'#fff0e9');path([['M',29,79],['L',43,79],['L',46,86],['L',26,86],['Z']],'#d69bb1',clothLine);}
   else if(top==='jacket'){stroke([['M',36,57],['L',36,92]],'#9a8195',1.7);for(let y=65;y<90;y+=6){stroke([['M',24,y],['Q',29,y+2,35,y]],'#a991a3');stroke([['M',37,y],['Q',43,y+2,48,y]],'#a991a3');}stroke([['M',29,55],['Q',36,62,43,55]],'#faf3eb',3);}
   else if(top==='sweater'){stroke([['M',29,55],['Q',36,63,43,55]],'#fff1e9',2);for(let y=66;y<88;y+=6){stroke([['M',26,y],['L',46,y]],'#e8d8e8');for(let x=28;x<46;x+=5)rect(x,y+1,1,2,'#b39ebd');}}
   else if(top==='dress'||top==='ribbon-dress'){path([['M',27,54],['Q',36,63,45,54],['L',44,65],['Q',36,68,28,65],['Z']],'#f9e9e7',clothLine,1);stroke([['M',25,82],['L',47,82]],'#f9e9e7',2.7);if(top==='ribbon-dress'){path([['M',28,77],['L',36,81],['L',44,77],['L',44,87],['L',36,83],['L',28,87],['Z']],'#e9a9c7',clothLine,1);ellipse(36,82,2,2,'#d28daf');}}
   else if(top==='cassock'){rect(31,55,10,5,'#fff4e4');stroke([['M',36,61],['L',36,92]],'#b3a0ac');for(let y=65;y<91;y+=6)ellipse(37,y,0.7,0.7,'#e2c9c4');}
   else if(top==='santa'||top==='elf'){stroke([['M',25,58],['Q',36,65,47,58]],'#fff2e5',4);rect(34,64,4,17,'#fff1e7');rect(22,81,28,5,'#64545d');rect(33,79,7,9,'#d6b97e');rect(35,81,3,5,'#64545d');stroke([['M',23,90],['Q',36,94,49,90]],'#fff2e5',3.5);}
   else {path([['M',27,54],['L',36,62],['L',45,54],['L',42,66],['L',30,66],['Z']],'#f9e9df',clothLine);stroke([['M',36,66],['L',36,92]],'#9f8198');for(let y=70;y<89;y+=5)ellipse(37,y,1.1,1.1,'#f9f1e7');stroke([['M',26,80],['L',32,80]],'#9f8198');stroke([['M',40,80],['L',46,80]],'#9f8198');}
  }else if(top==='hoodie'){path([['M',25,55],['Q',36,50,47,55],['Q',46,69,36,72],['Q',26,69,25,55],['Z']],'#c68eac',clothLine);}
  if(skirt){const dress=['dress','ribbon-dress'].includes(top),plaid=a.uniform==='plaid'&&!dress;path([['M',24,83],['Q',36,87,48,83],['L',54,106],['Q',37,111,18,106],['Z']],dress?coat:plaid?'#c6b1da':'#d7c0a2',clothLine,1.3);for(let x=25;x<=47;x+=7)stroke([['M',x,88],['L',x+(x-36)*.22,105]],dress?'#a690bc':'#9f8caa',1.2);if(plaid||!dress)for(let y=91;y<106;y+=5)stroke([['M',22,y],['L',50,y]],plaid?'#a996c4':'#b79e85',.9);stroke([['M',20,105],['Q',37,109,52,105]],'#f4e4df',1.5);}
  if(priest){path([['M',24,85],['L',48,85],['L',51,112],['Q',36,115,21,112],['Z']],'#48434e',deep);stroke([['M',36,87],['L',36,112]],'#837582');}
  // Neck and head; subtle shadows, smaller ears and soft cheek curvature.
  path([['M',31,48],['L',41,48],['L',41,58],['Q',36,62,31,58],['Z']],shade,skinLine);
  ellipse(side?19:12,36,4.4,6.5,skin,skinLine,.95);if(!side)ellipse(60,36,4.4,6.5,skin,skinLine,.95);
  const head=side?[['M',19,16],['C',20,4,47,4,56,18],['Q',61,26,61,36],['Q',65,39,62,42],['Q',62,52,49,56],['Q',28,59,19,46],['Q',15,38,16,28],['Z']]:[['M',14,28],['C',14,10,24,7,36,7],['C',50,7,60,15,60,29],['L',60,40],['C',59,50,51,56,36,57],['C',21,57,13,50,12,40],['Z']];
  path(head,skin,skinLine,1.4);
  path(side?[['M',22,19],['Q',31,10,46,13],['Q',52,17,50,23],['Q',31,18,24,31],['Z']]:[['M',18,25],['Q',19,13,36,12],['Q',53,13,55,25],['Q',36,17,18,30],['Z']],sl);
  if(!back){
   if(side){ellipse(53,43,5,2.5,'#eaa49b');}else{ellipse(22,45,5.5,2.8,'#eaa49b');ellipse(50,45,5.5,2.8,'#eaa49b');}
   function drawEye(x,y){const ry=a.eyeShape==='narrow'?4.2:5.8;ellipse(x,y,3.8,ry,eye,deep,.8);ellipse(x-1.05,y-1.65,1.25,1.6,'#fff8ec');rect(x+1.1,y+2.3,1,1,'#e6bbc0');}
   if(side){stroke([['M',47,28],['Q',51,26,55,28]],hd,1.25);drawEye(52,35);stroke([['M',55,46],['Q',58,48,60,46]],'#a96f6e',1.15);}
   else {stroke([['M',22,27],['Q',26,25,30,27]],hd,1.25);stroke([['M',42,27],['Q',46,25,50,27]],hd,1.25);drawEye(26,35);drawEye(46,35);ellipse(36,43,1.15,1.65,shade);stroke([['M',33,49],['Q',36,52,39,49]],'#ad6e6a',1.25);}
   if(a.glasses==='round'){ellipse(side?52:26,35,6.3,6.8,null,'#8b7683',1.2);if(!side){ellipse(46,35,6.3,6.8,null,'#8b7683',1.2);stroke([['M',32,34],['Q',36,32,40,34]],'#8b7683',1.15);}}
  }
  // Crown and seven distinct cuts. Front hair is drawn after face and remains over forehead.
  if(back){
   path([['M',11,29],['C',10,10,22,4,36,4],['C',53,4,63,14,63,31],['Q',63,43,56,51],['Q',36,58,17,51],['Q',10,43,11,29],['Z']],hair,hd,1.5);
   path([['M',16,26],['C',16,14,27,7,38,7],['Q',52,8,59,22],['Q',43,14,33,14],['Q',22,15,16,26],['Z']],hi);
   for(let x=20;x<57;x+=8)stroke([['M',x,21],['Q',x-3,34,x,46]],hd,.8);
  }else{
   path([['M',12,31],['C',9,15,18,5,36,4],['C',53,4,63,15,63,31],['Q',61,34,59,37],['L',56,27],['Q',46,23,41,19],['Q',34,28,27,23],['Q',20,30,17,25],['L',13,36],['Z']],hair,hd,1.3);
   path([['M',15,23],['C',18,13,26,8,36,8],['C',46,8,53,13,58,23],['Q',45,15,37,14],['Q',24,15,15,23],['Z']],hi);
   stroke([['M',20,17],['Q',27,10,34,11]],sl,.9);
   if(a.hairStyle==='side-part'){path([['M',15,24],['Q',23,10,35,12],['Q',32,23,22,28],['L',18,34],['Z']],hair,hd);path([['M',37,12],['Q',52,12,59,24],['L',57,31],['Q',49,22,37,16],['Z']],hair,hd);}
   else if(['short','wavy-short'].includes(a.hairStyle)){path([['M',14,24],['Q',19,16,26,18],['Q',30,18,35,15],['Q',43,15,52,20],['L',57,25],['Q',49,22,45,24],['Q',40,27,36,22],['Q',31,27,27,22],['Q',22,27,17,25],['Z']],hair,hd,.7);}
   else {path([['M',14,26],['Q',18,17,26,17],['Q',37,12,46,18],['Q',56,18,58,27],['Q',51,26,46,22],['Q',39,29,34,22],['Q',27,28,22,23],['L',17,30],['Z']],hair,hd,.8);stroke([['M',22,19],['Q',25,19,28,16]],hi,1.4);stroke([['M',43,16],['Q',50,17,53,22]],hi,1.25);}
  }
  if(a.hairStyle==='bun'){ellipse(36,5,12,5.5,hair,hd,1.2);stroke([['M',29,4],['Q',36,0,43,4]],hi,1.5);}
  // Fitted scarf: the loop sits around the neck, the tail follows the body,
  // rear view draws the back of the loop, side view positions the tail on the visible shoulder.
  const scarf=season.accessory==='season-xmas-scarf'||a.accessory==='scarf';
  if(scarf){
   const c=season.accessory==='season-xmas-scarf'?'#db909f':'#a8c7dc',light=season.accessory==='season-xmas-scarf'?'#f4c2c6':'#e4eef4',edge=season.accessory==='season-xmas-scarf'?'#9a667e':'#7c9caf';
   path([['M',26,54],['Q',36,58,46,54],['Q',50,56,49,63],['Q',36,69,23,63],['Q',22,57,26,54],['Z']],c,edge,1.15);
   stroke([['M',25,59],['Q',36,64,47,59]],light,1.6);stroke([['M',26,62],['Q',36,66,47,62]],edge,.7);
   if(!back){const x=side?45:41;path([['M',x-3,62],['Q',x+3,62,x+7,66],['L',x+6,82],['Q',x+1,85,x-4,82],['Q',x-1,71,x-3,62],['Z']],c,edge,1.05);for(let y=68;y<82;y+=5)stroke([['M',x-2,y],['L',x+6,y]],light,1.3);for(let i=0;i<4;i++)rect(x-3+i*2,82,1,3,edge);}
  }
  // The foreground locks wrap around the neck and sit naturally OVER clothing edges.
  if((long||bobHair)&&!back){const end=long?82:58;for(const [sg,x] of [[1,13],[-1,59]]){if(side&&sg===-1)continue;ctx.save();ctx.translate(x,0);ctx.scale(sg,1);
   path([['M',0,22],['Q',8,21,8,33],['C',6,47,11,50,6,61],['C',3,70,10,end-7,4,end],['Q',-3,end+2,-4,end-6],['C',-8,end-13,1,55,-2,44],['Q',-6,33,0,22],['Z']],hair,hd,1.1);
   stroke([['M',2,29],['C',1,41,7,47,1,60],['Q',0,end-7,3,end-4]],hi,1.9);
   if(a.hairStyle==='braids'){for(let y=47;y<83;y+=7){ellipse(2,y,5,4,hair,hd,.9);stroke([['M',0,y-2],['L',4,y+1]],hi,1);}rect(0,82,5,3,'#eac2c8');}
   ctx.restore();}}
  if(a.accessory==='cross'&&!back){stroke([['M',29,57],['Q',36,72,43,57]],'#d5af78',1.05);rect(35,66,2,8,'#d3aa71');rect(32,69,8,2,'#d3aa71');}
  if(a.accessory==='satchel'){if(!back)stroke([['M',27,57],['L',49,86]],'#a38479',2.4);else stroke([['M',44,57],['L',23,86]],'#a38479',2.4);const bx=back?17:45;path([['M',bx,79],['Q',bx+7,77,bx+14,80],['L',bx+15,91],['Q',bx+7,95,bx,92],['Z']],'#daaec1','#9a7789',1.3);stroke([['M',bx+1,83],['Q',bx+7,86,bx+14,83]],'#f7dbe3',1.7);ellipse(bx+7,86,1.3,1.3,'#d29c73');}
  if(a.beret){path([['M',13,15],['Q',9,3,28,1],['Q',50,-1,58,11],['L',60,16],['Q',36,20,13,15],['Z']],'#9e89b9','#79638c',1.15);stroke([['M',23,5],['Q',35,2,47,6]],'#c7b5d9',1.7);}
  if(a.ribbon||a.accessory==='bow'){const x=side?24:17;path([['M',x-8,7],['L',x,11],['L',x+8,7],['L',x+7,18],['L',x,14],['L',x-7,18],['Z']],a.accessory==='bow'?'#e8c9a7':'#e6abc2','#a87b8f');ellipse(x,12,2.2,2.3,'#f7e3d1');}
  if(a.headset){stroke([['M',14,28],['Q',12,5,36,6],['Q',60,5,60,28]],'#a28bb7',2.6);ellipse(13,32,3.8,7,'#c3b0d8','#8b76a1');if(!side)ellipse(59,32,3.8,7,'#c3b0d8','#8b76a1');}
  if(season.accessory==='season-xmas-antlers'){for(const [x,sg] of [[22,-1],[50,1]]){stroke([['M',x,9],['L',x+sg*4,1],['L',x+sg*3,0],['M',x+sg*3,4],['L',x+sg*7,1]],'#ac7d69',2.4);}stroke([['M',19,9],['Q',36,3,53,9]],'#a97e6d',2);}
  if(season.accessory==='season-xmas-star'){const x=51,y=13;const points=[];for(let j=0;j<10;j++){const ang=-Math.PI/2+j*Math.PI/5,r=j%2?2.8:6;points.push([j?'L':'M',x+Math.cos(ang)*r,y+Math.sin(ang)*r]);}points.push(['Z']);path(points,'#ffdf99','#c89b6f',1);}
  ctx.restore();
 }
 function frame(role,value,dir='down',step=0){const c=document.createElement('canvas');c.width=W;c.height=H;const ctx=c.getContext('2d');draw(ctx,role,defaultLook(role,value),dir,step);
  // Eliminate translucent outer pixels while retaining deliberate internal edge shading.
  const im=ctx.getImageData(0,0,W,H);for(let i=3;i<im.data.length;i+=4){if(im.data[i]<95)im.data[i]=0;else im.data[i]=255;}ctx.putImageData(im,0,0);return c;
 }
 function atlas(role,value){const a=defaultLook(role,value),key=role+JSON.stringify(a);if(cache.has(key))return cache.get(key);const c=document.createElement('canvas');c.width=576;c.height=1240;const g=c.getContext('2d');g.imageSmoothingEnabled=false;['down','left','up','right'].forEach((dir,x)=>{for(let y=0;y<5;y++)g.drawImage(frame(role,a,dir,y),x*144,y*248,144,248);});const url=c.toDataURL('image/png');if(cache.size>=32)cache.delete(cache.keys().next().value);cache.set(key,url);return url;}
 function preview(role,value,dir='down'){return frame(role,value,dir).toDataURL('image/png');}
 // v0.282: user's supplied front body, preserved as imported PNG.
 // No invented side/back or old costume art on this body.
 const referenceOnly=role=>['student','teacher','guardian'].includes(role);
 const assetRoot=new URL('.',document.currentScript.src);
 const baseUrl=new URL('village-pixel-base.png?v=288',assetRoot).href;
 const atlasUrl=new URL('village-pixel-base-atlas.png?v=288',assetRoot).href;
 window.JPVillagePixel={referenceOnly,atlas:(role,value)=>referenceOnly(role)?(window.JPVillageWardrobe?.composed(value?.fashion,value?.seasonal,value)?.atlas||atlasUrl):atlas(role,value),preview:(role,value,dir)=>referenceOnly(role)?(window.JPVillageWardrobe?.composed(value?.fashion,value?.seasonal,value)?.preview||baseUrl):preview(role,value,dir)};
})();

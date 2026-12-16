/* Original layered pixel avatars for Talent Village. 48×82 pixels per pose.
   The atlas is exported with nearest-neighbour scaling to the legacy 4×5 format. */
(() => {
  'use strict';
  const W=48,H=82, cache=new Map();
  const skin={light:['#f9d8bf','#eeb79f','#bd8170'],peach:['#f5c3a0','#df947e','#ad6c5d'],warm:['#e8b68e','#c58965','#9b624c'],brown:['#b77f5b','#966045','#684335']};
  const hair={brown:['#5b3b30','#795044','#a06b51'],black:['#35303c','#504856','#6b6474'],chestnut:['#7b4136','#a65e43','#c17d5c'],blond:['#b78b51','#dec08a','#f9e1a9'],silver:['#817c90','#bebace','#f2ecf2'],lavender:['#65528a','#9980c1','#c8b2e0'],pink:['#966376','#cc91a6','#f2bac9']};
  const eyes={brown:'#573735',black:'#382e3e',purple:'#77538b',blue:'#527d9a',green:'#4d7861'};
  const adults={
    'purple-wave':{hairStyle:'long',hairColor:'lavender',glasses:'round',coat:'#9a8ac1',pants:'#524966'},
    'brown-bun':{hairStyle:'bun',hairColor:'brown',coat:'#c48877',pants:'#79534e',ribbon:true},
    'black-beret':{hairStyle:'long',hairColor:'black',coat:'#736d88',pants:'#504e65',beret:true},
    'pink-braids':{hairStyle:'braids',hairColor:'pink',coat:'#d99aa9',pants:'#886b91',ribbon:true},
    'black-hood':{hairStyle:'short',hairColor:'black',coat:'#66647c',pants:'#565267',hood:true},
    'blond-bow':{hairStyle:'long',hairColor:'blond',coat:'#a8bd95',pants:'#6e8b84',ribbon:true},
    'silver-headset':{hairStyle:'bob',hairColor:'silver',coat:'#8fa9c7',pants:'#64738d',headset:true}
  };
  const outline='#493747', dark='#392e43';
  function getAppearance(role,value={}) {
    const base={hairStyle:role==='priest'?'wavy-short':'short',hairColor:'brown',skin:'light',face:'round',eyeShape:'round',eyeColor:role==='priest'?'purple':'brown',glasses:role==='priest'?'round':'none',uniform:'trousers'};
    return {...base,...value,...(adults[value.preset]||{})};
  }
  function draw(ctx,role,a,dir,frame) {
    const [sk,sh,ss]=skin[a.skin]||skin.light,[hc,hm,hh]=hair[a.hairColor]||hair.brown;
    const eye=eyes[a.eyeColor]||eyes.brown,side=dir==='left'||dir==='right',back=dir==='up',flip=dir==='left';
    const skirt=role==='student'&&(a.uniform==='skirt'||a.top==='dress'),priest=role==='priest',student=role==='student';
    const top=student?(a.top||'uniform'):'preset',topColors={lilac:'#ad91c8',cream:'#ddd0b7',blue:'#93adc5',rose:'#d6a0ad'},shoeColors={school:'#53485c',sneaker:'#e1d8d2',boots:'#9a745a'};
    const coat=priest?'#34303f':student?(top==='uniform'?'#535777':topColors[a.topColor]||'#ad91c8'):a.coat||'#a798bc',pants=priest?'#37313e':student?'#c5aa86':a.pants||'#776b86';
    const r=(x,y,w,h,color)=>{ctx.fillStyle=color;ctx.fillRect(x,y,w,h);};
    // Scan-line polygons: strictly integer pixels, no smooth vector edges.
    function poly(points,color){let ys=points.map(p=>p[1]),lo=Math.min(...ys),hi=Math.max(...ys);ctx.fillStyle=color;for(let y=lo;y<=hi;y++){const line=y+.5,inter=[];for(let i=0,j=points.length-1;i<points.length;j=i++){let [x1,y1]=points[j],[x2,y2]=points[i];if((y1>line)!==(y2>line))inter.push(x1+(line-y1)*(x2-x1)/(y2-y1));}inter.sort((a,b)=>a-b);for(let i=0;i<inter.length-1;i+=2){let x=Math.ceil(inter[i]-.5),end=Math.floor(inter[i+1]-.5);if(end>=x)ctx.fillRect(x,y,end-x+1,1);}}}
    function shape(points,inside,edge=outline){poly(points,edge);const cx=points.reduce((n,p)=>n+p[0],0)/points.length,cy=points.reduce((n,p)=>n+p[1],0)/points.length;poly(points.map(([x,y])=>[x+Math.sign(cx-x),y+Math.sign(cy-y)]),inside);}
    ctx.save();if(flip){ctx.translate(W,0);ctx.scale(-1,1);}
    const stride=frame===1?2:frame===3?-2:0,bob=frame===2?1:0;
    ctx.translate(0,bob);
    // Hair behind shoulders; visible around the edges of the garments.
    if(['long','braids','bob'].includes(a.hairStyle)){
      const end=a.hairStyle==='bob'?43:a.hairStyle==='braids'?59:56;
      shape([[10,15],[18,9],[33,9],[40,18],[40,end-6],[37,end],[31,end-3],[28,end],[18,end],[11,end-3],[8,end-8]],hc);
      r(10,27,2,Math.max(7,end-32),hm);r(36,25,2,Math.max(8,end-31),hm);
    }
    // Legs and shoes (independent swing).
    const leg=(x,lift)=>{r(x,60,10,14-lift,outline);r(x+1,60,8,13-lift,skirt?sk:pants);r(x+1,64,2,8-lift,skirt?sh:'#a48b79');r(x-1,73-lift,12,7,outline);r(x,74-lift,10,4,priest?'#39323e':shoeColors[a.shoes]||'#53485c');r(x,75-lift,7,1,a.shoes==='sneaker'?'#f8f2e9':'#827287');if(a.shoes==='sneaker')r(x+1,77-lift,9,1,'#f8f0e6');};
    if(side){leg(19,Math.max(0,-stride));leg(25,Math.max(0,stride));}else{leg(13,Math.max(0,stride));leg(25,Math.max(0,-stride));}
    // Arms and hands.
    const arm=(x,yo)=>{shape([[x,39+yo],[x+6,40+yo],[x+8,54+yo],[x+6,60+yo],[x+1,59+yo],[x-1,53+yo]],coat);r(x+1,55+yo,5,4,sk);r(x+1,58+yo,4,1,sh);};
    arm(side?13:9,Math.max(0,stride));if(!side)arm(32,Math.max(0,-stride));
    // Upper body, collar, garment panels, hems.
    shape([[15,36],[21,35],[28,35],[34,38],[36,58],[34,61],[14,61],[12,58]],coat);
    r(15,41,2,16,student?'#7b7d9b':priest?'#555064':'#d1bdd9');r(32,46,2,11,priest?'#252231':'#766482');r(15,59,18,1,priest?'#24202d':'#74617f');
    if(!back&&!side){
      if(student&&top==='uniform'){poly([[18,37],[24,40],[30,37],[28,52],[24,56],[20,52]],'#a48767');poly([[19,36],[24,40],[21,44],[16,39]],'#f3e3d7');poly([[29,36],[24,40],[27,44],[32,39]],'#f3e3d7');poly([[23,40],[26,40],[27,49],[24,52],[22,49]],'#c37d59');r(28,51,2,2,'#ccb28a');}
      else if(student&&top==='sweater'){poly([[18,37],[24,40],[30,37],[28,42],[20,42]],'#f2e3e7');for(let yy=46;yy<58;yy+=5){r(17,yy,14,1,'#f3e0ed');r(20,yy+1,2,1,'#7f6a99');r(26,yy+1,2,1,'#7f6a99');}r(15,59,18,1,'#766484');}
      else if(student&&top==='dress'){poly([[16,36],[24,40],[32,36],[30,42],[18,42]],'#f5e8ec');r(15,53,18,2,'#f5e8ec');r(22,52,4,4,'#e9c8d4');}
      else if(student&&top==='jacket'){r(23,39,2,20,'#786980');for(let yy=44;yy<59;yy+=5){r(15,yy,8,1,'#8d7d99');r(25,yy,9,1,'#8d7d99');}r(17,39,4,2,'#f0e6ed');r(27,39,4,2,'#f0e6ed');}
      else if(priest){r(21,36,7,4,'#f4ebe1');r(24,40,1,19,'#777283');for(let y=44;y<59;y+=5)r(25,y,1,1,'#afa5aa');}
      else{poly([[18,37],[24,41],[30,37],[27,45],[21,45]],'#f5e8dc');r(23,45,2,14,'#7a688d');for(let y=47;y<59;y+=5)r(25,y,2,1,'#e6d7d2');r(16,52,5,1,'#7a688d');r(28,52,4,1,'#7a688d');}
    }else if(!back){r(26,38,7,3,priest?'#eee9e0':'#f5e8dc');r(30,42,1,14,'#7b647e');}
    if(priest){shape([[14,56],[34,56],[36,72],[34,75],[13,75],[11,72]],'#34303f');r(15,61,2,10,'#504b5e');r(24,58,1,15,'#777283');}
    if(skirt){shape([[14,57],[34,57],[38,70],[37,73],[11,73],[10,70]],top==='dress'?coat:'#c7ac8b');for(let x=13;x<37;x+=5)r(x,61,1,10,top==='dress'?'#8d7d99':'#866e73');if(top!=='dress')for(let y=63;y<73;y+=4)r(13,y,22,1,'#a98d80');r(12,71,24,1,top==='dress'?'#eee0eb':'#e2c7a0');}
    // Neck and large expressive head, with varied cheek and chin silhouettes.
    r(21,33,7,7,outline);r(22,33,5,6,sh);
    const jaw=a.face==='oval'?[[36,31],[32,38],[17,38],[11,31]]:a.face==='soft'?[[39,29],[35,35],[30,38],[18,38],[12,35],[9,29]]:[[40,27],[37,33],[32,36],[16,36],[11,33],[8,27]];
    if(side)shape([[13,8],[31,7],[38,12],[41,21],[43,25],[40,28],[38,33],[32,36],[18,36],[11,29],[10,17]],sk);
    else {shape([[8,17],[10,11],[15,7],[32,7],[39,12],[41,18],...jaw],sk);if(!back){r(6,22,4,7,outline);r(7,23,3,5,sk);r(39,22,4,7,outline);r(39,23,3,5,sk);}}
    // Hair crown and individually shaped fringe.
    if(back){shape([[8,17],[9,11],[15,6],[21,4],[31,5],[39,11],[42,19],[40,31],[35,36],[15,36],[9,30]],hc);poly([[12,17],[15,9],[22,7],[31,8],[37,12],[39,17],[31,13],[23,11],[15,16]],hm);r(14,20,2,10,hm);r(29,17,2,14,hm);r(20,10,6,1,hh);}
    else {
      shape([[8,19],[8,13],[12,8],[17,5],[24,4],[32,5],[39,10],[41,16],[40,22],[36,17],[13,17],[10,22]],hc);
      poly([[10,14],[15,8],[23,6],[32,7],[38,12],[39,15],[31,11],[24,10],[17,11],[12,17]],hm);
      r(17,8,8,1,hh);r(14,10,3,1,hh);r(30,10,4,1,hh);
      if(a.hairStyle==='side-part')poly([[11,13],[24,9],[35,14],[38,21],[32,18],[27,15],[20,21],[15,19],[11,24]],hc);
      else if(a.hairStyle==='wavy-short'||a.hairStyle==='long'||a.hairStyle==='bob'||a.hairStyle==='braids'){poly([[9,16],[15,11],[23,13],[30,11],[38,15],[40,22],[35,20],[31,17],[28,21],[24,17],[20,21],[16,17],[10,23]],hc);r(18,14,2,2,hm);r(30,14,2,2,hm);}
      else {poly([[9,14],[19,11],[32,12],[39,17],[38,20],[31,17],[24,19],[17,17],[11,21]],hc);r(15,14,6,1,hm);}
      if(a.hairStyle==='braids'){for(const x of [8,35]){for(let y=28;y<55;y+=6){shape([[x,y],[x+7,y],[x+9,y+4],[x+4,y+7],[x,y+4]],hm,hc);}r(x+2,54,5,2,'#c77f97');}}
      if(a.hairStyle==='bun'){shape([[17,6],[15,3],[18,0],[29,0],[33,4],[31,8]],hc);r(20,2,9,2,hm);}
      const ey=(x,y)=>{if(a.eyeShape==='narrow'){r(x,y+2,6,2,eye);r(x+1,y+1,4,1,eye);r(x+4,y+2,1,1,'#fff9ea');}else{r(x+1,y,4,7,eye);r(x,y+1,6,5,eye);r(x+1,y+1,2,2,'#fff7e9');r(x+4,y+4,1,1,'#cda4ad');if(a.eyeShape==='soft')r(x,y,5,1,outline);}};
      if(side){ey(31,22);r(33,19,5,1,hc);r(34,31,4,1,'#ad6f67');r(33,28,5,2,'#e9a398');}
      else {r(13,19,6,1,hc);r(29,19,6,1,hc);ey(13,22);ey(29,22);r(10,29,6,2,'#e9a398');r(32,29,6,2,'#e9a398');r(23,29,2,2,sh);r(22,32,4,1,'#a96b67');r(23,33,2,1,'#a96b67');}
      if(a.glasses==='round'){const lens=(x,y)=>{r(x+1,y,7,1,'#746277');r(x,y+1,1,7,'#746277');r(x+8,y+1,1,7,'#746277');r(x+1,y+8,7,1,'#746277');};if(side)lens(29,21);else{lens(11,21);lens(28,21);r(20,25,8,1,'#746277');}}
    }
    if(a.hood){poly([[7,18],[8,9],[14,4],[24,2],[35,5],[41,12],[42,19],[38,15],[33,8],[23,7],[13,11],[11,18]],'#655d77');r(11,11,2,6,'#9b90aa');}
    if(a.accessory==='scarf'&&student){shape([[14,37],[33,37],[35,41],[32,45],[16,44],[13,41]],'#b1c5da');r(15,40,18,1,'#e9edf2');if(!back){shape([[26,42],[32,41],[33,54],[26,55]],'#b1c5da');r(27,48,5,1,'#e9edf2');r(27,53,5,1,'#e9edf2');}}
    if(a.accessory==='cross'&&student&&!back){r(23,41,2,8,'#d4b084');r(21,44,6,2,'#d4b084');}
    if(a.beret){shape([[11,8],[13,4],[25,2],[37,5],[39,10],[17,12]],'#77638b');r(22,4,9,1,'#b7a0ca');}
    if(a.ribbon){shape([[9,9],[15,11],[19,8],[20,16],[15,14],[9,17]],'#d9a2af');r(14,12,3,3,'#e9c9d3');}
    if(a.headset){r(8,11,2,18,'#726384');r(38,11,2,18,'#726384');r(7,21,5,9,'#8b7aa9');r(37,21,5,9,'#8b7aa9');}
    ctx.restore();
  }
  function frame(role,value,dir='down',step=0) {
    const c=document.createElement('canvas');c.width=W;c.height=H;draw(c.getContext('2d'),role,getAppearance(role,value),dir,step);return c;
  }
  function atlas(role,value) {
    const a=getAppearance(role,value),key=role+JSON.stringify(a);if(cache.has(key))return cache.get(key);
    const c=document.createElement('canvas');c.width=576;c.height=1240;const g=c.getContext('2d');g.imageSmoothingEnabled=false;
    ['down','left','up','right'].forEach((dir,x)=>{for(let y=0;y<5;y++)g.drawImage(frame(role,a,dir,y),x*144,y*248,144,248);});
    const url=c.toDataURL('image/png');if(cache.size>=32)cache.delete(cache.keys().next().value);cache.set(key,url);return url;
  }
  function preview(role,value,dir='down'){return frame(role,value,dir).toDataURL('image/png');}
  window.JPVillagePixel={atlas,preview};
})();

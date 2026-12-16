/* Original tiny pixel-art props for the existing room layout. No remote assets. */
const villageRoomPixelCache=new Map();
function villageRoomItemKind(item){
 const name=String(item?.name||'').toLowerCase();
 if(item?.category==='pet'){
  if(/고양|냥|cat/.test(name))return 'cat';
  if(/강아지|개|멍|dog|puppy/.test(name))return 'dog';
  if(/토끼|rabbit|bunny/.test(name))return 'rabbit';
  if(/순록|루돌프|reindeer/.test(name))return 'deer';
  return 'pet';
 }
 if(/침대|bed/.test(name))return 'bed';
 if(/소파|쇼파|couch|sofa/.test(name))return 'sofa';
 if(/의자|스툴|chair|stool/.test(name))return 'chair';
 if(/책상|탁자|테이블|식탁|desk|table/.test(name))return 'table';
 if(/책장|선반|책꽂|shelf|book/.test(name))return 'shelf';
 if(/옷장|서랍|수납|장롱|옷걸|wardrobe|cabinet|drawer/.test(name))return 'cabinet';
 if(/화분|꽃|나무|식물|plant|flower/.test(name))return 'plant';
 if(/조명|스탠드|램프|전등|lamp|light/.test(name))return 'lamp';
 if(/카펫|카페트|러그|매트|rug|carpet/.test(name))return 'rug';
 if(/시계|clock/.test(name))return 'clock';
 return 'decor';
}
function villageRoomItemTone(item){
 const n=String(item?.name||'').toLowerCase();
 if(/분홍|핑크|pink|장미/.test(n))return 'pink';
 if(/보라|라벤더|purple|lavender/.test(n))return 'purple';
 if(/하늘|파랑|블루|blue/.test(n))return 'blue';
 if(/초록|민트|그린|green|mint/.test(n))return 'green';
 if(/흰|화이트|white|아이보리/.test(n))return 'cream';
 if(/노랑|옐로|yellow|금색/.test(n))return 'yellow';
 return 'purple';
}
function villageRoomNormalizeLayout(value){
 const cells=new Set(),ids=new Set(),list=[];
 for(const p of Array.isArray(value)?value.slice(0,40):[]){
  if(!p||typeof p.id!=='string'||!p.id||typeof p.name!=='string'||!['furniture','pet'].includes(p.category)||!Number.isInteger(p.x)||!Number.isInteger(p.y)||p.x<0||p.x>7||p.y<0||p.y>4)continue;
  const cell=p.y*8+p.x;if(cells.has(cell)||ids.has(p.id))continue;cells.add(cell);ids.add(p.id);list.push({id:p.id,name:p.name,category:p.category,x:p.x,y:p.y});
 }
 return list.sort((a,b)=>a.y-b.y||a.x-b.x);
}
function villageRoomGeometry(layout){
 return villageRoomNormalizeLayout(layout).map(p=>{
  const cx=205+p.x*160,foot=450+p.y*70,kind=villageRoomItemKind(p),pet=p.category==='pet',rug=kind==='rug';
  return {item:p,x:cx-54,y:foot-96,w:108,h:110,z:foot+8,solid:!pet&&!rug,footprint:[kind,cx-28,foot-13,56,31,!pet&&!rug]};
 });
}
function villageRoomSprite(item){
 const kind=villageRoomItemKind(item),tone=villageRoomItemTone(item),key=kind+'|'+tone;if(villageRoomPixelCache.has(key))return villageRoomPixelCache.get(key);
 const colors={purple:['#9C77BC','#C9B0E1','#F0E2FA'],pink:['#B77494','#E5A4BD','#F9DCE5'],blue:['#588DAA','#98C9D9','#D9F2F4'],green:['#67957D','#9CCC9F','#E2F1C7'],cream:['#AE9B82','#E2D6BC','#FFF4DD'],yellow:['#B0914B','#E5C776','#FFF0BA']}[tone], [dark,mid,light]=colors;
 const canvas=document.createElement('canvas');canvas.width=28;canvas.height=28;const c=canvas.getContext('2d');if(!c)return '';
 const r=(x,y,w,h,col)=>{c.fillStyle=col;c.fillRect(x,y,w,h)};
 const edge='#594356',wood='#96694E',woodLight='#CF9D75',woodDark='#78523F';
 const shadow=(x=4,w=20)=>{r(x,24,w,2,'#71536133');r(x+2,26,w-4,1,'#71536122')};
 const box=(x,y,w,h,fill,high=light)=>{r(x,y,w,h,edge);r(x+1,y+1,w-2,h-2,fill);r(x+2,y+1,w-4,1,high)};
 const sparkle=(x,y)=>{r(x,y,1,5,'#FFF0B5');r(x-2,y+2,5,1,'#FFF0B5')};
 if(kind==='bed'){shadow();box(4,3,20,22,woodLight,'#E8B992');box(6,6,16,17,mid);box(7,7,14,5,'#FAF3EA','#FFF');r(7,13,14,8,light);r(7,16,14,1,mid);r(7,20,14,2,dark);r(5,24,3,2,woodDark);r(20,24,3,2,woodDark);}
 else if(kind==='sofa'){shadow(2,24);box(4,6,20,14,mid);box(2,12,5,11,dark);box(21,12,5,11,dark);box(7,15,14,8,mid);r(8,16,5,1,light);r(15,16,5,1,light);r(13,16,1,6,dark);r(5,23,3,2,edge);r(20,23,3,2,edge);box(8,8,5,5,light);box(15,8,5,5,'#E7AD89','#FCD5B8');}
 else if(kind==='chair'){shadow(7,14);box(8,4,12,12,mid);r(10,7,8,5,light);box(6,16,16,5,woodLight,'#E9B88B');r(8,20,3,5,woodDark);r(17,20,3,5,woodDark);}
 else if(kind==='table'){shadow(3,22);r(5,16,3,9,woodDark);r(20,16,3,9,woodDark);box(3,10,22,8,woodLight,'#F5C49D');r(5,11,18,3,'#E5B58D');r(6,16,16,1,woodDark);box(12,6,6,5,mid);r(13,5,4,2,light);}
 else if(kind==='shelf'){shadow(4,20);box(5,2,18,22,woodLight,'#E3B58D');for(let b=0;b<3;b++){const y=4+b*6;r(7,y,14,5,woodDark);for(let k=0;k<4;k++){r(8+k*3,y+1,2,4,[mid,'#D88A85','#E2C478','#7BA995'][k]);r(8+k*3,y+1,2,1,light)}r(7,y+5,14,1,'#E2B185')}r(6,23,3,2,woodDark);r(19,23,3,2,woodDark);}
 else if(kind==='cabinet'){shadow(4,20);box(5,2,18,22,mid);for(let i=0;i<3;i++){box(7,5+i*6,14,5,light);r(13,7+i*6,2,1,woodDark)}r(6,24,3,1,edge);r(19,24,3,1,edge);}
 else if(kind==='plant'){shadow(7,14);box(9,17,10,8,'#B98871','#EBC6A9');r(13,7,2,11,'#4D795A');for(const [x,y,w,h] of [[5,8,7,5],[16,7,7,5],[7,12,6,4],[15,12,7,4],[11,3,6,6]]){r(x,y,w,h,'#67936A');r(x+1,y,w-2,1,'#AAD19A')}r(12,4,4,2,'#F1A5B5');r(13,3,2,4,'#F6CCCD');}
 else if(kind==='lamp'){shadow(8,12);r(13,10,2,13,woodDark);box(8,22,12,3,woodLight);r(8,4,12,2,edge);r(7,6,14,7,edge);r(8,6,12,6,light);r(9,6,10,1,'#FFF7D1');r(7,13,14,1,dark);sparkle(23,5);}
 else if(kind==='rug'){shadow(2,24);box(2,8,24,16,dark);box(4,10,20,12,mid);r(6,12,16,8,light);r(10,14,8,4,mid);r(12,15,4,2,dark);for(let x=3;x<26;x+=4){r(x,7,2,1,light);r(x,24,2,1,light);}}
 else if(kind==='clock'){shadow(7,14);box(5,3,18,17,woodLight);box(7,5,14,13,'#FFF3DC');r(13,7,1,6,edge);r(13,12,5,1,edge);r(11,21,6,3,woodDark);}
 else if(item?.category==='pet'){
  const fur=kind==='dog'?'#CF9A70':kind==='deer'?'#B78054':kind==='cat'?'#E7C3A4':'#F2E8E2';
  const shade=kind==='dog'?'#9B674D':kind==='deer'?'#88573F':'#C4A9A6';shadow(6,16);
  if(kind==='rabbit'){box(8,2,4,11,fur);box(16,2,4,11,fur);r(9,4,2,6,'#E5A5B6');r(17,4,2,6,'#E5A5B6');}
  else if(kind==='deer'){r(7,3,2,10,woodDark);r(5,3,2,5,woodDark);r(19,3,2,10,woodDark);r(21,3,2,5,woodDark);}
  else {box(5,7,6,8,kind==='dog'?shade:fur);box(17,7,6,8,kind==='dog'?shade:fur);if(kind==='cat'){r(7,5,3,4,fur);r(18,5,3,4,fur)}}
  box(7,17,14,9,fur);box(5,10,18,12,fur);r(8,12,12,5,fur);r(9,15,2,2,edge);r(17,15,2,2,edge);r(12,17,4,2,kind==='deer'?'#DA7371':shade);r(13,19,2,1,edge);r(7,18,3,1,'#EDADAF');r(18,18,3,1,'#EDADAF');r(9,24,3,2,shade);r(16,24,3,2,shade);r(12,22,4,1,mid);
 }
 else {shadow(5,18);box(6,18,16,6,woodLight);box(9,7,10,12,mid);r(11,9,6,8,light);r(13,9,2,8,mid);r(10,12,8,2,mid);sparkle(21,7);}
 const url=canvas.toDataURL('image/png');villageRoomPixelCache.set(key,url);return url;
}

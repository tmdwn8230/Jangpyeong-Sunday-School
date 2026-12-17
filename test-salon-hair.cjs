const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),{createCanvas,Image,loadImage}=require('@napi-rs/canvas');
class LocalImage extends Image {set src(v){const p=new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,'');try{super.src=fs.readFileSync(p)}catch(e){queueMicrotask(()=>this.onerror?.(e));}}}
const window={},document={currentScript:{src:'https://example.invalid/village-wardrobe.js'},createElement(tag){const c=createCanvas(1,1);c.setAttribute=()=>{};return c}},ctx=vm.createContext({window,document,Image:LocalImage,URL,console,Event,setTimeout,clearTimeout,fetch:async v=>({ok:true,json:async()=>JSON.parse(fs.readFileSync(new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,''),'utf8'))})});
for(const f of ['village-wardrobe.js','village-avatar.js'])vm.runInContext(fs.readFileSync(f,'utf8'),ctx);
(async()=>{const w=window.JPVillageWardrobe,api=window.JPVillagePixel;assert.equal(await w.ready,true);assert.equal(w.salonData.styles.length,19);
assert.equal(w.salonData.colors.length,14);assert.equal(w.salonData.bangs.length,4);
const sheet=createCanvas(170*7,210*3),g=sheet.getContext('2d');g.fillStyle='#F4F1FA';g.fillRect(0,0,sheet.width,sheet.height);
const all=new Set();for(let j=0;j<w.salonData.styles.length;j++){const s=w.salonData.styles[j],id='ref-salon-hair-'+s.key;const p=api.preview('student',{bodyPreset:'girl',fashion:{refHair:id}}),im=await loadImage(Buffer.from(p.split(',')[1],'base64'));assert.equal(im.width,288);assert.equal(im.height,496);all.add(p);const x=j%7*170,y=Math.floor(j/7)*210;g.drawImage(im,0,0,288,348,x+20,y,130,157);g.font='13px sans-serif';g.textAlign='center';g.fillStyle='#34303F';g.fillText(s.key,x+85,y+178);g.fillText(s.price+' T',x+85,y+194);const ico=w.itemIcon(w.byId[id],{bodyPreset:'girl'});assert.equal(ico.width,100);}
assert.equal(all.size,19);
fs.writeFileSync('salon-hair-check.png',sheet.toBuffer('image/png'));
const style='ref-salon-hair-hippie-long';const views=createCanvas(288*4,496),vg=views.getContext('2d');vg.fillStyle='#F4F1FA';vg.fillRect(0,0,views.width,views.height);
const variations=[['full','platinum-lavender'],['see','platinum-sky'],['side','platinum-pink'],['see','ash-platinum']];
const unique=new Set();for(let i=0;i<variations.length;i++){const [b,c]=variations[i],p=api.preview('student',{bodyPreset:'boy',fashion:{refHair:style,refBangs:'ref-salon-bangs-'+b,refHairColor:'ref-salon-color-'+c}});unique.add(p);const im=await loadImage(Buffer.from(p.split(',')[1],'base64'));vg.drawImage(im,i*288,0);}
assert.equal(unique.size,4);fs.writeFileSync('salon-gradient-check.png',views.toBuffer('image/png'));
const f={refHair:'ref-salon-hair-pomade'},p1=api.preview('student',{fashion:f}),p2=api.preview('student',{fashion:{...f,refBangs:'ref-salon-bangs-full'}});assert.equal(p1,p2);assert.equal(w.salonMode(f).bangs,false);assert.equal(w.salonMode({refHair:'ref-salon-hair-bald'}).color,false);
const bald={refHair:'ref-salon-hair-bald'},b1=api.preview('student',{fashion:bald}),b2=api.preview('student',{fashion:{...bald,refHairColor:'ref-salon-color-pink'}});assert.equal(b1,b2);
assert.equal(w.mappings['ref-salon-bangs-see'].slot,'bangs');assert.equal(w.mappings['ref-salon-color-platinum-lavender'].slot,'haircolor');
console.log('PASS: 19 different hairstyles; 4 shared fringe options; 14 color recipes; shop thumbnail; shared gradient; fixed and bald compatibility.');
})().catch(e=>{console.error(e);process.exitCode=1});

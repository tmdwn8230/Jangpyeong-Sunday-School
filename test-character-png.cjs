const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),{createCanvas,Image,loadImage}=require('@napi-rs/canvas');
const virtual=new Map(),requested=new Set(),events=[];
const local=v=>new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,'');
class LocalImage extends Image{
 set src(v){const p=local(v);requested.add(p);try{if(virtual.has(p))super.src=virtual.get(p);else super.src=fs.readFileSync(p)}catch(e){queueMicrotask(()=>this.onerror?.(e));}}
}
const window={},document={currentScript:{src:'https://example.invalid/app/village-wardrobe.js'},createElement(){const c=createCanvas(1,1);c.setAttribute=()=>{};return c},dispatchEvent(e){events.push(e.type)}},ctx=vm.createContext({window,document,Image:LocalImage,URL,console,Event,setTimeout,clearTimeout,fetch:async v=>({ok:true,json:async()=>JSON.parse(fs.readFileSync(local(v),'utf8'))})});
for(const f of ['village-wardrobe.js','village-avatar.js'])vm.runInContext(fs.readFileSync(f,'utf8'),ctx);
const pause=ms=>new Promise(r=>setTimeout(r,ms));const png=async s=>loadImage(Buffer.from(s.split(',')[1],'base64'));
const pixel=async(s,x,y)=>{const i=await png(s),c=createCanvas(i.width,i.height),g=c.getContext('2d');g.drawImage(i,0,0);return Array.from(g.getImageData(x,y,1,1).data)};
(async()=>{const w=window.JPVillageWardrobe,api=window.JPVillagePixel;assert.equal(await w.ready,true);
 const manifest=w.getManifest();assert.equal(Object.keys(manifest.hair).length,19);assert.equal(Object.keys(manifest.bangs).length,3);assert.equal(Object.keys(manifest.colors).length,14);
 const f={bodyPreset:'girl',fashion:{refHair:'ref-salon-hair-hippie-long',refHairColor:'ref-salon-color-platinum-lavender',refBangs:'ref-salon-bangs-see'}};
 const p=api.preview('student',f),im=await png(p);assert.equal(im.width,288);assert.equal(im.height,496);
 const q=await png(api.atlas('student',f));assert.equal(q.width,576);assert.equal(q.height,1240);
 const posed=api.preview('student',{...f,pose:'book'});assert.notEqual(p,posed);
 const dress={refDress:'ref-alb-white'},mixed={...dress,refTop:'ref-puffer-white',refBottom:'ref-wide-gray'};assert.equal(api.preview('student',{fashion:dress}),api.preview('student',{fashion:mixed}));
 const unique=new Set();for(const s of w.salonData.styles){const look={fashion:{refHair:'ref-salon-hair-'+s.key}};unique.add(api.preview('student',look));assert.equal(w.itemIcon(w.byId[look.fashion.refHair],look).width,100);}assert.equal(unique.size,19);
 // Supply an exact PNG override before that path is requested. The rendered pixels must be preserved.
 const fake=createCanvas(144,248),fg=fake.getContext('2d');fg.fillStyle='#12FF34';fg.fillRect(64,4,10,7);
 virtual.set('assets/character/hair/ivy/colors/sky/front_hair.png',fake.toBuffer('image/png'));
 const changed={fashion:{refHair:'ref-salon-hair-ivy',refHairColor:'ref-salon-color-sky'}};
 api.preview('student',changed);for(let i=0;i<40&&!events.length;i++)await pause(30);await pause(300);
 const actual=api.preview('student',changed);assert.deepEqual(await pixel(actual,132,12),[18,255,52,255]);assert(requested.has('assets/character/hair/ivy/colors/sky/front_hair.png'));
 // The player renderer uses no runtime geometry APIs.
 for(const source of ['village-wardrobe.js','village-avatar.js'])assert(!/\.beginPath\(|\.ellipse\(|\.fillRect\(|\.stroke\(|\.bezierCurveTo\(/.test(fs.readFileSync(source,'utf8')));
 assert(api.atlas('priest',{}).includes('assets/character/fallback/priest-atlas.png'));
 console.log('PASS: raster-only player rendering, PNG override replaces pixels exactly, 19 hairstyles, dress suppression, old raster poses, 576×1240 atlas, priest PNG.');
})().catch(e=>{console.error(e);process.exitCode=1});

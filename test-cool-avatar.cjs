const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),{createCanvas,Image,loadImage}=require('@napi-rs/canvas');
class LocalImage extends Image {set src(v){super.src=fs.readFileSync(new URL(v).pathname.split('/').pop())}}
const window={},document={currentScript:{src:'https://example.invalid/village-wardrobe.js'},createElement(tag){const c=createCanvas(1,1);c.setAttribute=()=>{};return c}},ctx=vm.createContext({window,document,Image:LocalImage,URL,console});
for(const f of ['village-wardrobe.js','village-avatar.js'])vm.runInContext(fs.readFileSync(f,'utf8'),ctx);
(async()=>{const w=window.JPVillageWardrobe,api=window.JPVillagePixel;assert.equal(await w.ready,true);
const load=async opts=>loadImage(Buffer.from(api.preview('student',opts).split(',')[1],'base64'));
const opts=[{bodyPreset:'boy'},{bodyPreset:'girl'},{bodyPreset:'girl',expression:'joy'},{bodyPreset:'girl',pose:'prayer'},{bodyPreset:'boy',pose:'book'},{bodyPreset:'boy',pose:'wave'},{bodyPreset:'girl',fashion:{refHair:'ref-wave-bangs-silver',refTop:'ref-puffer-white',refBottom:'ref-wide-gray',refShoes:'ref-sneakers-white'}},{bodyPreset:'girl',pose:'book',fashion:{refHair:'ref-wave-bangs-silver',refTop:'ref-puffer-white',refBottom:'ref-wide-gray',refShoes:'ref-sneakers-white'}},{bodyPreset:'girl',fashion:{refDress:'ref-alb-white'}},{bodyPreset:'girl',seasonal:{outfit:'season-xmas-santa'}},{bodyPreset:'girl',seasonal:{outfit:'season-xmas-reindeer-suit'}}];
const sheet=createCanvas(288*6,496*2),g=sheet.getContext('2d');g.fillStyle='#F3F1FA';g.fillRect(0,0,sheet.width,sheet.height);
for(let i=0;i<opts.length;i++){const im=await load(opts[i]);assert.equal(im.width,288);assert.equal(im.height,496);g.drawImage(im,i%6*288,Math.floor(i/6)*496);}
fs.writeFileSync('cool-avatar-poses.png',sheet.toBuffer('image/png'));
const dress={refDress:'ref-alb-white'},extra={...dress,refTop:'ref-puffer-white',refBottom:'ref-wide-gray'};assert.equal(api.preview('student',{fashion:dress}),api.preview('student',{fashion:extra}));
const set=new Set();for(const v of Object.values(w.byId)){const patch=w.mappings[v.id].patch;const url=api.preview('student',{bodyPreset:'girl',fashion:patch});assert.match(url,/^data:image\/png/);set.add(url);}
assert(set.size>=123);
const atlas=await loadImage(Buffer.from(api.atlas('student',{bodyPreset:'girl',pose:'prayer'}).split(',')[1],'base64'));assert.equal(atlas.width,576);assert.equal(atlas.height,1240);console.log('PASS: '+set.size+' distinct item looks; defaults, expressions, four poses, dress suppression, 576×1240 gameplay atlas.');})().catch(e=>{console.error(e);process.exitCode=1});

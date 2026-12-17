const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),{createCanvas,Image,loadImage}=require('@napi-rs/canvas');
class E{constructor(tag){this.tagName=tag;this.children=[];this.dataset={};this.attributes={};this.isConnected=true;this.style={setProperty(){}};this.textContent=''}append(...els){this.children.push(...els)}replaceChildren(...els){this.children=els}replaceChild(newC,old){this.children[this.children.indexOf(old)]=newC}get firstChild(){return this.children[0]}setAttribute(k,v){this.attributes[k]=v}getAttribute(k){return this.attributes[k]}}
function make(tag){if(tag==='canvas'){const c=createCanvas(1,1);c.setAttribute=()=>{};return c}return new E(tag)}
const requested=[],manifest=JSON.parse(fs.readFileSync('assets/character/manifest.json','utf8'));class LocalImage extends Image {set src(v){try{if(v.startsWith('data:image/png;base64,')){super.src=Buffer.from(v.split(',')[1],'base64');return;}const p=new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,'');requested.push(p);if(manifest.requiredPngs.some(x=>p==='assets/character/'+x))throw Error('simulated individual PNG request blocked');super.src=fs.readFileSync(p);}catch(e){queueMicrotask(()=>this.onerror?.(e));}}}
const window={},document={currentScript:{src:'https://example.test/app/village-wardrobe.js'},createElement:make},ctx=vm.createContext({window,document,Image:LocalImage,URL,console,Event,setTimeout,clearTimeout,fetch:async()=>{throw Error('CSP blocks same-origin fetch')},confirm:()=>true});
const packs=fs.readdirSync('.').filter(f=>/^village-character-png-\d+\.js$/.test(f)).sort();
for(const f of [...packs,'village-wardrobe.js','village-avatar.js','village-fashion.js'])vm.runInContext(fs.readFileSync(f,'utf8'),ctx);
assert.equal(Object.keys(window.JPVillageCharacterPngs).length,manifest.requiredPngs.length);
for(const f of manifest.requiredPngs)assert(Buffer.from(window.JPVillageCharacterPngs[f].split(',')[1],'base64').equals(fs.readFileSync('assets/character/'+f)));
(async()=>{assert.equal(await window.JPVillageWardrobe.ready,true);
const w=window.JPVillageWardrobe,api=window.JPVillagePixel;
// The default footwear image includes upper-leg pixels. The actual skirt PNG
// must remain visible in front of them where its hem is opaque.
const skirt=await loadImage('assets/character/bottom/default-girl.png'),girlImage=await loadImage(Buffer.from(api.preview('teacher',{bodyPreset:'girl'}).split(',')[1],'base64'));
const skirtCanvas=createCanvas(288,496),sk=skirtCanvas.getContext('2d'),girlCanvas=createCanvas(288,496),gc=girlCanvas.getContext('2d');sk.imageSmoothingEnabled=false;sk.drawImage(skirt,0,0,288,496);gc.drawImage(girlImage,0,0);
for(const [x,y] of [[110,420],[170,420],[110,430],[174,430]]){const a=sk.getImageData(x,y,1,1).data,b=gc.getImageData(x,y,1,1).data;assert(a[3]>245);for(let i=0;i<3;i++)assert(Math.abs(a[i]-b[i])<12,'shoe skin must not cover skirt hem');}

assert.equal(w.assetFailures().length,0);assert(!requested.some(p=>manifest.requiredPngs.some(x=>p==='assets/character/'+x)));assert(!requested.some(p=>/fallback\/(items|rear|pose-arms)\.png$/.test(p)));
for(const bodyPreset of ['boy','girl']){
 const base={bodyPreset};
 const moods=['smile','joy','prayer','greeting'].map(expression=>api.preview('teacher',{...base,expression,pose:'stand'}));assert.equal(new Set(moods).size,4);assert(moods.every(x=>x.startsWith('data:image/png')));
 const poses=['stand','prayer','book','wave'].map(pose=>api.preview('teacher',{...base,pose,previewExpression:'smile'}));assert.equal(new Set(poses).size,4);assert(poses.every(x=>x.startsWith('data:image/png')));
}
vm.runInContext(`
const user={id:'demo'},villageMembership={role:'student'};
const villageAvatarRole=m=>m.role,villageAppearanceNormalize=(r,b)=>b,villageAppearanceSave=()=>true,villageAppearanceLoad=()=>({bodyPreset:'girl',expression:'smile'}),villageWalletNumber=n=>n+' T';
const inventory=new Set(),mock={base:{bodyPreset:'girl',expression:'smile'},equipped:{}},client={rpc:async(name,p)=>{if(name==='jp_village_checkout_batch'){for(const i of p.p_items){balance-=i.price;inventory.add(i.id)}return{data:{}}}if(name==='jp_village_wear_batch'){for(const i of p.p_changes){if(i.item){if(!inventory.has(i.item))return{error:{code:'42501'}};mock.equipped[i.slot]=i.item}else delete mock.equipped[i.slot]}return{data:{}}}if(p.p_action==='save')mock.base=p.p_base;return{data:{role:'student',...mock}};}};
function node(tag,text='',cls=''){const e=document.createElement(tag);e.textContent=text;e.className=cls;return e}function actionButton(label,fn){const b=node('button',label);b.onclick=fn;return b}
let balance=1200;async function readVillageWallet(){const items=Object.values(window.JPVillageWardrobe.byId).map(v=>({id:v.id,name:v.label,category:'outfit',price:v.price,owned:inventory.has(v.id)}));return{role:'student',balance,shop_open:true,items,inventory:items.filter(i=>i.owned)};}
const panel=node('div');villageFashionEditor(panel,'student','demo',()=>{},()=>{});`,ctx);
await new Promise(r=>setTimeout(r,30));const panel=vm.runInContext('panel',ctx),find=(el,p)=>p(el)?el:(el.children||[]).map(e=>find(e,p)).find(Boolean);
function click(p){const b=find(panel,p);assert(b);assert(!b.disabled);b.onclick();return b}
const preset=find(panel,e=>e.attributes?.['aria-label']==='기본 캐릭터'),expression=find(panel,e=>e.attributes?.['aria-label']==='표정'),pose=find(panel,e=>e.attributes?.['aria-label']==='동작 미리보기'),portrait=find(panel,e=>e.tagName==='img');
const save=find(panel,e=>e.attributes?.['aria-label']==='보유 아이템 착용 저장');
assert(!save.disabled);assert(!preset.disabled);
const cardButtons=(function collect(e){return [e,...(e.children||[]).flatMap(collect)]})(panel).filter(e=>e.tagName==='button'&&e.children.some(c=>c.width===100)&&e.attributes?.['aria-label']&&!['헤어','상의','하의','전신','신발','장신구','전체'].includes(e.attributes['aria-label']));
assert(cardButtons.length>=19);for(const b of cardButtons){assert(!b.disabled);const c=b.children.find(x=>x.width===100);assert(c.getContext('2d').getImageData(0,0,100,100).data.some((v,i)=>i%4===3&&v>0));}
// Every card is rendered using its own item, not the selected hairstyle.
const thumbs=()=>{const buttons=(function collect(e){return [e,...(e.children||[]).flatMap(collect)]})(panel).filter(e=>e.tagName==='button'&&e.children.some(c=>c.width===100)&&e.attributes?.['aria-label']&&!['헤어','상의','하의','전신','신발','장신구','전체'].includes(e.attributes['aria-label']));return Object.fromEntries(buttons.map(b=>[b.attributes['aria-label'],b.children.find(c=>c.width===100).toBuffer('image/png').toString('base64')]));};
const origThumbs=thumbs();assert.equal(Object.keys(origThumbs).length,19);assert.equal(new Set(Object.values(origThumbs)).size,19);assert(!origThumbs['긴 생머리']);
click(e=>e.attributes?.['aria-label']==='양머리(뿌까머리)');assert.deepEqual(thumbs(),origThumbs);
click(e=>e.attributes?.['aria-label']==='장발 히피펌(젤리펌)');assert.deepEqual(thumbs(),origThumbs);
click(e=>e.textContent==='앞머리'&&e.tagName==='button');const bangs=thumbs();assert(bangs['앞머리 없음']);assert.equal(new Set(['풀뱅','시스루뱅','사이드뱅','앞머리 없음'].map(k=>bangs[k])).size,4);
const pNone=portrait.src;click(e=>e.attributes?.['aria-label']==='앞머리 없음');assert.notEqual(portrait.src,pNone);assert.equal(w.mappings['ref-salon-bangs-none'].patch.refBangs,'ref-salon-bangs-none');
assert.equal(w.byId['ref-salon-bangs-none'].price,0);
const defaultGirl=api.preview('student',{bodyPreset:'girl'}),fullDefault=api.preview('student',{bodyPreset:'girl',fashion:{refBangs:'ref-salon-bangs-full'}});
assert(defaultGirl===fullDefault,'full bangs on the reference girl must be exactly the original PNG composition');
assert.notEqual(api.preview('student',{bodyPreset:'girl',fashion:{refBangs:'ref-salon-bangs-none'}}),defaultGirl);
const prior=portrait.src;expression.value='joy';expression.onchange();assert.notEqual(portrait.src,prior);const joyful=portrait.src;
pose.value='wave';pose.onchange();assert.notEqual(portrait.src,joyful);
click(e=>e.tagName==='button'&&e.textContent==='×');expression.value='joy';expression.onchange();preset.value='boy';preset.onchange();save.onclick();await new Promise(r=>setTimeout(r,50));
assert.equal(vm.runInContext('mock.base.bodyPreset',ctx),'boy');assert.equal(vm.runInContext('mock.base.expression',ctx),'joy');
assert(!save.disabled);
// Even if artwork is fully offline, the account's base and expression can be saved.
Object.defineProperty(w,'ready',{value:Promise.resolve(false),configurable:true});
vm.runInContext("const offlinePanel=node('div');villageFashionEditor(offlinePanel,'student','demo',()=>{},()=>{});",ctx);
await new Promise(r=>setTimeout(r,30));const offline=vm.runInContext('offlinePanel',ctx);
const offlinePreset=find(offline,e=>e.attributes?.['aria-label']==='기본 캐릭터');const offlineSave=find(offline,e=>e.attributes?.['aria-label']==='보유 아이템 착용 저장');
assert(!offlineSave.disabled);offlinePreset.value='girl';offlinePreset.onchange();offlineSave.onclick();await new Promise(r=>setTimeout(r,50));assert.equal(vm.runInContext('mock.base.bodyPreset',ctx),'girl');
console.log('PASS: 77 byte-identical embedded PNGs; blocked fetch and individual PNG requests; 19 distinct hairstyle cards, retired duplicate hidden, four distinct fringe choices; 4 expressions and 4 poses for each preset; saved base and expression.');
})().catch(e=>{console.error(e);process.exitCode=1});

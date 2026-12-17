const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),{createCanvas,Image}=require('@napi-rs/canvas');
class E{constructor(tag){this.tagName=tag;this.children=[];this.dataset={};this.attributes={};this.isConnected=true;this.style={setProperty(){}};this.textContent=''}append(...els){this.children.push(...els)}replaceChildren(...els){this.children=els}replaceChild(newC,old){this.children[this.children.indexOf(old)]=newC}get firstChild(){return this.children[0]}setAttribute(k,v){this.attributes[k]=v}getAttribute(k){return this.attributes[k]}}
function make(tag){if(tag==='canvas'){const c=createCanvas(1,1);c.setAttribute=()=>{};return c}return new E(tag)}
class LocalImage extends Image {set src(v){const p=new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,'');try{super.src=fs.readFileSync(p)}catch(e){queueMicrotask(()=>this.onerror?.(e));}}}
const window={},document={currentScript:{src:'https://example.test/app/village-wardrobe.js'},createElement:make},ctx=vm.createContext({window,document,Image:LocalImage,URL,console,Event,setTimeout,clearTimeout,fetch:async v=>({ok:true,json:async()=>JSON.parse(fs.readFileSync(new URL(v).pathname.replace(/^\/app\//,'').replace(/^\//,''),'utf8'))}),confirm:()=>true});
for(const f of ['village-wardrobe.js','village-avatar.js','village-fashion.js'])vm.runInContext(fs.readFileSync(f,'utf8'),ctx);
(async()=>{assert.equal(await window.JPVillageWardrobe.ready,true);vm.runInContext(`
const user={id:'demo'},villageMembership={role:'student'};
const villageAvatarRole=m=>m.role,villageAppearanceNormalize=(r,b)=>b,villageAppearanceSave=()=>true,villageAppearanceLoad=()=>({bodyPreset:'girl',expression:'smile'}),villageWalletNumber=n=>n+' T';
const inventory=new Set(),mock={base:{bodyPreset:'girl',expression:'smile'},equipped:{}},client={rpc:async(name,p)=>{if(name==='jp_village_checkout_batch'){for(const i of p.p_items){balance-=i.price;inventory.add(i.id)}return{data:{}}}if(name==='jp_village_wear_batch'){for(const i of p.p_changes){if(i.item){if(!inventory.has(i.item))return{error:{code:'42501'}};mock.equipped[i.slot]=i.item}else delete mock.equipped[i.slot]}return{data:{}}}if(p.p_action==='save')mock.base=p.p_base;return{data:{role:'student',...mock}};}};
function node(tag,text='',cls=''){const e=document.createElement(tag);e.textContent=text;e.className=cls;return e}function actionButton(label,fn){const b=node('button',label);b.onclick=fn;return b}
let balance=1200;async function readVillageWallet(){const items=Object.values(window.JPVillageWardrobe.byId).map(v=>({id:v.id,name:v.label,category:'outfit',price:v.price,owned:inventory.has(v.id)}));return{role:'student',balance,shop_open:true,items,inventory:items.filter(i=>i.owned)};}
const panel=node('div');villageFashionEditor(panel,'student','demo',()=>{},()=>{});`,ctx);
await new Promise(r=>setTimeout(r,30));const panel=vm.runInContext('panel',ctx),find=(el,p)=>p(el)?el:(el.children||[]).map(e=>find(e,p)).find(Boolean);
function click(p){const b=find(panel,p);assert(b);assert(!b.disabled);b.onclick();return b}
const picture=find(panel,e=>e.attributes?.['aria-label']==='장발 히피펌(젤리펌)');assert(picture?.children.some(e=>e.width===100));
assert(!find(panel,e=>e.tagName==='button'&&e.textContent==='앞머리'));
click(e=>e.attributes?.['aria-label']==='장발 히피펌(젤리펌)');click(e=>e.tagName==='button'&&e.textContent==='염색');click(e=>e.attributes?.['aria-label']==='라벤더 블룸');click(e=>e.textContent==='구매하기 · 450 T (2개)');click(e=>e.textContent==='구매하기');await new Promise(r=>setTimeout(r,50));assert.equal(vm.runInContext('inventory.size',ctx),2);
assert(find(panel,e=>e.textContent==='바로 착용하시겠습니까?'));assert.equal(vm.runInContext('mock.equipped.hair',ctx),undefined);
click(e=>e.textContent==='예, 바로 착용');await new Promise(r=>setTimeout(r,50));assert.equal(vm.runInContext('mock.equipped.hair',ctx),'ref-salon-hair-hippie-long');assert.equal(vm.runInContext('mock.equipped.haircolor',ctx),'ref-salon-color-platinum-lavender');assert.equal(vm.runInContext('balance',ctx),750);
click(e=>e.tagName==='button'&&e.textContent==='헤어스타일');click(e=>e.attributes?.['aria-label']==='양머리(뿌까머리)');click(e=>e.textContent==='구매하기 · 220 T');click(e=>e.textContent==='구매하기');await new Promise(r=>setTimeout(r,50));assert.equal(vm.runInContext('inventory.size',ctx),3);
click(e=>e.textContent==='아니요, 나중에');assert.equal(vm.runInContext('mock.equipped.hair',ctx),'ref-salon-hair-hippie-long');assert.equal(vm.runInContext('balance',ctx),530);
click(e=>e.attributes?.['aria-label']==='포마드');assert(!find(panel,e=>e.tagName==='button'&&e.textContent==='앞머리'));click(e=>e.attributes?.['aria-label']==='대머리');assert(find(panel,e=>e.tagName==='button'&&e.textContent==='염색').disabled);
// Explicitly separate inventory and store, without losing the prior purchase flow.
vm.runInContext("const closetPanel=node('div');villageFashionEditor(closetPanel,'student','demo',()=>{},()=>{},'closet');const shopPanel=node('div');villageFashionEditor(shopPanel,'student','demo',()=>{},()=>{},'shop');",ctx);
await new Promise(r=>setTimeout(r,60));
const closetPanel=vm.runInContext('closetPanel',ctx),shopPanel=vm.runInContext('shopPanel',ctx);
assert(find(closetPanel,e=>e.textContent==='내 캐릭터'));
assert(find(shopPanel,e=>e.textContent==='달란트 상점'));
assert(find(closetPanel,e=>e.attributes?.['aria-label']==='장발 히피펌(젤리펌)'));
assert(!find(closetPanel,e=>e.attributes?.['aria-label']==='단발 물결펌'));
assert(find(shopPanel,e=>e.attributes?.['aria-label']==='단발 물결펌'));
assert(!find(shopPanel,e=>e.attributes?.['aria-label']==='장발 히피펌(젤리펌)'));
assert(find(shopPanel,e=>e.attributes?.['aria-label']==='보유 아이템 착용 저장').hidden);
console.log('PASS: grouped purchase; immediate yes equips, later preserves original look and purchases; fringe hidden; bald dye disabled.');
})().catch(e=>{console.error(e);process.exitCode=1});

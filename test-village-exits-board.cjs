const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
const src=fs.readFileSync('auth.js','utf8');
function section(start,end){const i=src.indexOf(start);assert(i>=0,start);const j=src.indexOf(end,i+start.length);assert(j>i,end);return src.slice(i,j);}
const ctx=vm.createContext({console});vm.runInContext(section('const villageWorldScale=','/* v0.97:'),ctx);
assert.equal(vm.runInContext("villagePlots.some(x=>x[0]==='shop')",ctx),false);
assert.equal(vm.runInContext("villageDestinations.some(x=>x[0]==='shop')",ctx),false);
assert.equal(vm.runInContext("villageWalkable(2260,1480)",ctx),true,'retired shop footprint is walkable');
assert.equal(vm.runInContext("villageDestinations.some(x=>x[0]==='notice')",ctx),true);
assert.equal(vm.runInContext("villageInteriorTests.notice",ctx),undefined);
assert.equal(vm.runInContext("villageInteriorTests.shop",ctx),undefined);
const ids=vm.runInContext("Object.keys(villageInteriorTests)",ctx);assert.equal(ids.length,6);
vm.runInContext(`
class E {constructor(tag,text='',cls=''){this.tag=tag;this.textContent=text;this.children=[];this.isConnected=true;this.hidden=false;this.attrs={};const set=new Set(cls.split(' ').filter(Boolean));this.classList={add:(...names)=>names.forEach(n=>set.add(n)),remove:(...names)=>names.forEach(n=>set.delete(n)),contains:n=>set.has(n)};}setAttribute(k,v){this.attrs[k]=v;}append(...e){this.children.push(...e);}replaceChildren(...e){this.children=e;}querySelectorAll(){return [];}querySelector(t){return this.children.find(e=>e.tag===t)||null;}focus(){this.focused=true;}}
function node(tag,text='',cls=''){return new E(tag,text,cls)};function actionButton(label,fn){const b=node('button',label);b.onclick=fn;return b;}
const user={id:'a'},actor='a',dialog={open:true},facility=node('div'),joy=node('div'),controls=node('div'),avatarRole='student',adminAllowed=false;
let scene='plaza',interiorTest=false,x=250,y=934,plazaPosition=[x,y],interiorPosition=null,churchPanelEpoch=0;
let returned=0,noticeReads=0,interiorStarts=0,walkStops=0;
function stop(){walkStops++};function closeGuide(){};function renderVillageReadOnly(root,id){assertNotice(id);noticeReads++;};
function assertNotice(id){if(id!=='notice')throw Error('wrong board');}
function returnPlaza(){returned++;scene='plaza';interiorTest=false;syncFacilityExit();}
function openScene(){throw Error('notice must never open an indoor scene');}
function startInteriorTest(id){interiorStarts++;scene=id;interiorTest=true;syncFacilityExit();}
`,ctx);
vm.runInContext(section("const facilityExit=actionButton('나가기'"," const sceneMenu="),ctx);
vm.runInContext(section(" function closeChurchPanel("," function openChurchPanel("),ctx);
vm.runInContext(section(" function openNoticeBoard("," function enterInterior("),ctx);
// Extract enterInterior by line; it is a single complete function.
const enterLine=src.split('\n').find(l=>l.trim().startsWith('function enterInterior('));vm.runInContext(enterLine,ctx);
vm.runInContext("enterInterior(villageDestinations.find(p=>p[0]==='notice'))",ctx);
assert.equal(vm.runInContext("scene",ctx),'plaza');assert.equal(vm.runInContext("interiorTest",ctx),false);assert.equal(vm.runInContext("noticeReads",ctx),1);assert.equal(vm.runInContext("interiorStarts",ctx),0);assert.equal(vm.runInContext("facility.hidden",ctx),false);assert.equal(vm.runInContext("joy.hidden",ctx),true);
vm.runInContext("facility.children[0].children[1].onclick()",ctx);
assert.equal(vm.runInContext("facility.hidden",ctx),true);assert.equal(vm.runInContext("joy.hidden",ctx),false);assert.equal(vm.runInContext("x+','+y",ctx),'250,934');
for(const id of ids){vm.runInContext(`enterInterior(villageDestinations.find(p=>p[0]===${JSON.stringify(id)}));`,ctx);assert.equal(vm.runInContext("facilityExit.hidden",ctx),false);vm.runInContext("facilityExit.onclick()",ctx);assert.equal(vm.runInContext("scene",ctx),'plaza');assert.equal(vm.runInContext("facilityExit.hidden",ctx),true);}
assert.equal(vm.runInContext("returned",ctx),ids.length);
assert(!src.includes("makeVillagePortal(interiorLayer"));assert(!src.includes("villageInteriorAtExit"));
assert(src.includes("if(id==='notice'){")&&src.includes("'data-board-interact':'1'"));
assert(src.includes("map.append(controls,joy,facility,guidePanel,facilityExit)"));
assert(src.includes("const closet=actionButton('내 캐릭터',()=>openRoomAvatar('closet'),true)"));
const html=fs.readFileSync('auth.html','utf8');assert(html.includes('.village-facility-exit[hidden]'));assert(html.includes('.village-board-prompt{display:none}'));
assert(src.includes("const shop=actionButton('달란트 상점',()=>openRoomAvatar('shop'),true)"));
assert(src.includes("questButton.setAttribute('aria-label','일일 미션')"));
assert(src.includes("map.append(questButton)"));
assert(src.includes("actionButton('×',closeVillagePreview,true)"));
assert(!src.includes("barActions.append(actionButton('홈',closeVillagePreview))"));
assert(!src.includes("barActions.insertBefore(videoButton"));
assert(!src.includes("barActions.prepend(guideButton,controlInfo)"));
assert(!src.includes("barActions.append(adminMenu)"));
console.log('PASS: six indoor facilities exit from any position; no indoor portal; retired shop walkable and absent from guide; outdoor notice opens/closes popup without moving player; character menu preserved.');

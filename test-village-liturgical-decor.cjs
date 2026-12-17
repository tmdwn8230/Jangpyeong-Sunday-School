const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const src=fs.readFileSync('auth.js','utf8');
function between(a,b){let i=src.indexOf(a),j=src.indexOf(b,i+a.length);assert(i>=0&&j>i,a);return src.slice(i,j);}
const ctx=vm.createContext({console});
vm.runInContext(between('const calDayMs=','const serverCalendarState='),ctx);
vm.runInContext(between('const villageChasublePalettes=','function villagePriestNpcMode('),ctx);
const presets=vm.runInContext("villageChurchPreviewPresets('2026-12-18')",ctx);
const p=Object.fromEntries(presets.map(p=>[p.id,p]));
function theme(id){const q=p[id];assert(q,id);return vm.runInContext('villageAltarTheme('+JSON.stringify(q.date)+','+q.minute+')',ctx);}
for(const id of ['ash','lent1','lent2','lent3','lent4'])assert.equal(theme(id).veiled,false,id);
assert.equal(theme('lent4').color,'rose');assert.equal(theme('lent4').flowers,'rose');
for(const id of ['lent5','palm','thursday','stripped','friday'])assert.equal(theme(id).veiled,true,id);
for(const id of ['unveiled','saturday','vigil','easter','pentecost','ordinary','advent1','christmas'])assert.equal(theme(id).veiled,false,id);
assert.equal(theme('lent1').flowers,'none');assert.equal(theme('lent5').flowers,'none');assert.equal(theme('palm').flowers,'palms');
for(const id of ['stripped','friday','unveiled','saturday']){const t=theme(id);assert.equal(t.candles,0);assert.equal(t.bare,true);}
assert.equal(theme('ordinary').candles,4);assert.equal(theme('ordinary-weekday').candles,2);
for(const id of ['thursday','vigil','easter','pentecost','christmas','christmas-eve'])assert.equal(theme(id).candles,6,id);
assert.equal(theme('pentecost').color,'red');
for(const [i,id] of ['advent1','advent2','rose','advent4'].entries())assert.equal(theme(id).advent,i+1,id);
assert.equal(theme('rose').color,'rose');assert.equal(vm.runInContext('villageAltarTheme('+JSON.stringify(p.rose.date)+',720,false).wax',ctx),'#F9F1DE');assert.notEqual(theme('rose').wax,'#F9F1DE');assert.equal(theme('advent1').flowers,'none');assert.equal(theme('christmas').flowers,'none');assert.equal(theme('vigil').paschal,true);
vm.runInContext(`
class E{
 constructor(tag,a={},p){this.tag=tag;this.attrs={...a};this.children=[];this.parent=null;this.dataset=new Proxy({}, {get:(_,k)=>this.attrs['data-'+k.replace(/[A-Z]/g,c=>'-'+c.toLowerCase())],set:(_,k,v)=>{this.attrs['data-'+k.replace(/[A-Z]/g,c=>'-'+c.toLowerCase())]=v;return true}});if(p)p.append(this);}
 append(c){if(c.parent){c.parent.children=c.parent.children.filter(x=>x!==c)}this.children.push(c);c.parent=this;}
 insertBefore(c,n){if(c.parent)c.parent.children=c.parent.children.filter(x=>x!==c);let i=this.children.indexOf(n);if(i<0)i=this.children.length;this.children.splice(i,0,c);c.parent=this;}
 get nextSibling(){return this.parent?.children[this.parent.children.indexOf(this)+1]||null;}
 getAttribute(k){return this.attrs[k]??null;}
 setAttribute(k,v){this.attrs[k]=String(v)}
 querySelectorAll(q){const m=q.match(/^\\[([^=\\]]+)(?:="([^"]+)")?\\]$/);if(!m)throw Error('unsupported '+q);let out=[];for(const c of this.children){if(c.attrs[m[1]]!==undefined&&(m[2]===undefined||String(c.attrs[m[1]])===m[2]))out.push(c);out.push(...c.querySelectorAll(q));}return out;}
 querySelector(q){return this.querySelectorAll(q)[0]||null;}
 serialize(){return '<'+this.tag+Object.entries(this.attrs).map(([k,v])=>' '+k+'="'+String(v).replace(/&/g,'&amp;').replace(/"/g,'&quot;')+'"').join('')+'>'+this.children.map(c=>c.serialize()).join('')+'</'+this.tag+'>';}
}
const interiorLayer=new E('svg',{xmlns:'http://www.w3.org/2000/svg',viewBox:'490 220 560 280',width:'560',height:'280'}),interiorDepth=new E('g',{},interiorLayer),interiorDepthItems=[];
const s=(tag,a,p)=>new E(tag,a,p);
const altar=s('g',{'data-map-object':'altar',transform:'translate(630 325)'},interiorDepth);
const veil=s('g',{'data-architecture':'crucifix-veil'},interiorLayer);
let scene='church',interiorTest=true;
`,ctx);
vm.runInContext(between(' function mountChurchChristmasDecor(',' function renderPriestNpc()'),ctx);
vm.runInContext('mountChurchTriduumDecor()',ctx);
const center=vm.runInContext(`(['data-church-festive-flowers','data-altar-palms','data-church-advent-wreath','data-church-nativity'].map(key=>{const items=interiorLayer.querySelectorAll('['+key+']');return [items.length,items[0].getAttribute('transform'),interiorDepth.children.indexOf(items[0]),interiorDepth.children.indexOf(interiorDepth.querySelector('[data-church-plain-altar]'))]}))`,ctx);
for(const [count,transform,idx,altarIdx] of center){assert.equal(count,1);assert.match(transform,/^translate\(768 445\)/);assert(idx>altarIdx);}
let prev=null;
for(const id of ['ordinary-weekday','ordinary','lent1','lent4','lent5','palm','thursday','friday','unveiled','saturday','vigil','easter','pentecost','advent1','rose','advent4','christmas','ordinary-weekday']){
 const q=p[id],t=theme(id);
 vm.runInContext('updateChurchTriduumDecor(villageTriduumScene('+JSON.stringify(q.date)+','+q.minute+'),villageChristmasDecor('+JSON.stringify(q.date)+','+q.minute+'),villageAltarTheme('+JSON.stringify(q.date)+','+q.minute+'))',ctx);
 const state=vm.runInContext(`({
  candles:interiorLayer.querySelectorAll('[data-altar-candle-pair]').filter(g=>g.getAttribute('display')!=='none').length,
  veil:veil.getAttribute('display')!=='none',
  bare:interiorLayer.querySelector('[data-triduum-bare]').getAttribute('display')!=='none',
  combined:altar.getAttribute('display')!=='none',
  flowers:interiorLayer.querySelector('[data-church-festive-flowers]').getAttribute('display')!=='none',
  palms:interiorLayer.querySelector('[data-altar-palms]').getAttribute('display')!=='none',
  frontal:interiorLayer.querySelector('[data-altar-frontal]')!==null,
  cloth:interiorLayer.querySelector('[data-altar-cloth]').getAttribute('display')!=='none',
  crib:interiorLayer.querySelector('[data-church-nativity]').getAttribute('display')!=='none',
  wax:interiorLayer.querySelector('[data-altar-candle-wax]').getAttribute('fill'),
  advent:interiorLayer.querySelectorAll('[data-advent-flame]').filter(g=>g.getAttribute('display')!=='none').length
 })`,ctx);
 assert.equal(state.candles,t.candles,id);assert.equal(state.veil,t.veiled,id);assert.equal(state.bare,t.bare,id);assert.equal(state.combined,false,id);assert.equal(state.flowers,!['none','palms'].includes(t.flowers),id);assert.equal(state.palms,t.flowers==='palms',id);assert.equal(state.frontal,false,id);assert.equal(state.cloth,!t.bare,id);assert.equal(state.crib,vm.runInContext('villageChristmasDecor('+JSON.stringify(q.date)+','+q.minute+').crib',ctx),id);assert(Number(state.flowers)+Number(state.palms)+Number(state.crib)+Number(state.advent>0)<=1,id+' center occupation');assert.equal(state.wax,t.wax,id);assert.equal(state.advent,t.advent,id);
 if(prev===id)throw Error('duplicate consecutive');prev=id;
 if(process.env.SVG_PREVIEW){fs.writeFileSync('/tmp/altar-'+id+'.svg',vm.runInContext('interiorLayer.serialize()',ctx));}
}
console.log('PASS: calendar and actual SVG layers: 2/4/6 candle counts, optional seasonal wax and bands, plain white altar cloth and centered seasonal ornaments, Lent I-IV uncovered, Lent V through Good Friday, Palm branches, bare Triduum, Easter candle, Advent wreath, and reset to normal.');

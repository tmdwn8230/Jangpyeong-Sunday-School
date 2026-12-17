/* v0.291: first-time body preset is account-scoped; saved avatars are not reset. */
const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
const auth=fs.readFileSync('auth.js','utf8'),fashion=fs.readFileSync('village-fashion.js','utf8');
const start=auth.indexOf('function villagePresetFromGender('),end=auth.indexOf('function villageAppearanceEditor(',start);
const a=fashion.indexOf('async function villageInitLook('),b=fashion.indexOf('async function villageSaveAccountLook(',a);
assert(start>=0&&end>start&&a>=0&&b>a);
const storage=new Map(),reads=[],calls=[];let serverBase=null,choice=null,gender='여';
const ctx=vm.createContext({
 user:{id:'own'},villageMembership:{role:'student',initialPreset:'girl'},
 localStorage:{getItem:k=>storage.get(k)||null,setItem:(k,v)=>storage.set(k,v)},
 villageAvatarRole:m=>m?.role==='teacher'&&m.teacher_slot==='priest'?'priest':m?.role,
 villageAdultRole:r=>['teacher','guardian'].includes(r),villageAdultPresets:[['default','기본']],villageAppearanceOptions:{},
 client:{from(t){assert.equal(t,'jp_students');return {select(f){assert.equal(f,'gender');return {eq(k,v){assert.equal(k,'id');reads.push(v);return {maybeSingle:async()=>({data:{gender},error:null})}}}}}}},
 villageLookCall:async(actor,role,action='status',extra={})=>{calls.push({actor,role,action,extra});return {base:serverBase};}
});
vm.runInContext(auth.slice(start,end),ctx);vm.runInContext(fashion.slice(a,b),ctx);
ctx.villageChooseInitialBodyPreset=async()=>choice;
const vmrun=code=>vm.runInContext(code,ctx);
(async()=>{
 assert.equal(await vmrun("villageResolveRegisteredPreset({user_metadata:{village_body_preset:'girl'}},{active:true,role:'teacher'},null)"),'girl');
 assert.equal(await vmrun("villageResolveRegisteredPreset({},{active:true,role:'student',student_id:'student-own'},null)"),'girl');
 assert.deepEqual(reads,['student-own']);
 assert.equal(await vmrun("villageResolveRegisteredPreset({},{active:true,role:'guardian',student_id:'child'},{relation:'모'})"),'girl');
 assert.equal(await vmrun("villageResolveRegisteredPreset({},{active:true,role:'guardian'},{relation:'부'})"),'boy');
 assert.equal(reads.length,1); // Never use the child's gender for a guardian.
 assert.equal(await vmrun("villageResolveRegisteredPreset({},{active:true,role:'teacher'},null)"),null);
 assert.equal(await vmrun("villageResolveRegisteredPreset({user_metadata:{village_body_preset:'girl'}},{active:true,role:'teacher',teacher_slot:'priest'},null)"),null);
 assert.equal(vmrun("villageAppearanceLoad('own','student').bodyPreset"),'girl');
 assert.equal(vmrun("villageAppearanceLoad('another','student').bodyPreset"),'boy');
 assert.equal(await vmrun("villageInitLook('own','student')"),true);
 assert.equal(calls.at(-1).action,'init');assert.equal(calls.at(-1).extra.base.bodyPreset,'girl');
 // Any saved server avatar wins over automatic settings, even if intentionally different.
 serverBase={bodyPreset:'boy'};calls.length=0;assert.equal(await vmrun("villageInitLook('own','student')"),true);assert.equal(calls.length,1);assert.equal(calls[0].action,'status');
 serverBase=null;storage.set('jp-village-appearance-v2:own:student',JSON.stringify({bodyPreset:'boy'}));calls.length=0;await vmrun("villageInitLook('own','student')");assert.equal(calls.at(-1).extra.base.bodyPreset,'boy');storage.clear();
 ctx.villageMembership={role:'teacher',initialPreset:null};choice='girl';calls.length=0;assert.equal(await vmrun("villageInitLook('own','teacher')"),true);assert.equal(calls.at(-1).extra.base.bodyPreset,'girl');
 choice=null;calls.length=0;assert.equal(await vmrun("villageInitLook('own','teacher')"),false);assert.equal(calls.length,1);
 ctx.villageMembership={role:'teacher',teacher_slot:'priest'};calls.length=0;await vmrun("villageInitLook('own','priest')");assert.equal(calls.at(-1).extra.base.bodyPreset,undefined);
 assert.match(fs.readFileSync('auth.html','utf8'),/id="avatarGender"/);assert.match(auth,/village_body_preset:preset/);
 console.log('PASS: signup preference, linked student gender, guardian relation, existing server/local look, unknown choice/cancel, fixed priest, account scope.');
})().catch(e=>{console.error(e);process.exitCode=1;});

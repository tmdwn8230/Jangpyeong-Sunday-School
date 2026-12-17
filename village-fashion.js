/* v0.281: owned cosmetic slots and account-wide saved looks. The server
   authorizes every save/equip; the catalogue and checkout remain authoritative. */
const villageFashionItems=Object.freeze({
 'fashion-mint-wave':{slot:'hair',patch:{hairStyle:'long',hairColor:'mint'}},
 'fashion-choco-bob':{slot:'hair',patch:{hairStyle:'bob',hairColor:'cocoa'}},
 'fashion-rose-hood':{slot:'top',patch:{top:'hoodie',topColor:'rose'}},
 'fashion-blue-cardigan':{slot:'top',patch:{top:'cardigan',topColor:'blue'}},
 'fashion-lavender-dress':{slot:'top',patch:{top:'ribbon-dress',topColor:'lilac'}},
 'fashion-denim':{slot:'bottom',patch:{uniform:'denim'}},
 'fashion-plaid':{slot:'bottom',patch:{uniform:'plaid'}},
 'fashion-white-high':{slot:'shoes',patch:{shoes:'high-top'}},
 'fashion-ribbon-shoes':{slot:'shoes',patch:{shoes:'ribbon'}},
 'fashion-bow':{slot:'accessory',patch:{accessory:'bow'}},
 'fashion-satchel':{slot:'accessory',patch:{accessory:'satchel'}}
});
const villageFashionCache=new Map(),villageFashionEpoch=new Map();
function villageFashionKey(actor,role){return actor+':'+role;}
function villageFashionOwnedPatch(equipped){
 const fashion={};for(const [slot,id] of Object.entries(equipped||{})){const item=villageFashionItems[id];if(item?.slot===slot)Object.assign(fashion,item.patch);}
 return fashion;
}
function villageLookNormalize(role,data){
 const equipped={};if(role!=='priest')for(const [slot,id] of Object.entries(data?.equipped||{})){if(villageFashionItems[id]?.slot===slot)equipped[slot]=id;}
 return {base:data?.base&&typeof data.base==='object'?villageAppearanceNormalize(role,data.base):null,equipped,fashion:villageFashionOwnedPatch(equipped)};
}
function villageLookRead(actor,role){return villageFashionCache.get(villageFashionKey(actor,role))||{base:null,equipped:{},fashion:{}};}
function villageWorldAppearance(actor,role){const look=villageLookRead(actor,role);return {...(look.base||villageAppearanceLoad(actor,role)),fashion:look.fashion};}
function villagePeerLook(role,base,row){const look=villageLookNormalize(role,row?.look);return {...(look.base||base),fashion:look.fashion};}
async function villageLookCall(actor,role,action='status',extra={}){
 if(!actor||user?.id!==actor||villageAvatarRole(villageMembership)!==role)throw Error('membership changed');
 const key=villageFashionKey(actor,role),epoch=(villageFashionEpoch.get(key)||0)+1;villageFashionEpoch.set(key,epoch);
 const args={p_action:action};if(extra.base)args.p_base=extra.base;if(extra.item)args.p_item=extra.item;if(extra.slot)args.p_slot=extra.slot;
 const {data,error}=await client.rpc('jp_village_look',args);
 if(error)throw error;if(!data||data.role!==role||user?.id!==actor||villageAvatarRole(villageMembership)!==role)throw Error('invalid wardrobe');
 const look=villageLookNormalize(role,data);
 if(villageFashionEpoch.get(key)===epoch){villageFashionCache.set(key,look);if(look.base)villageAppearanceSave(actor,role,look.base);}
 return look;
}
async function villageInitLook(actor,role){
 const look=await villageLookCall(actor,role);
 if(!look.base)await villageLookCall(actor,role,'init',{base:villageAppearanceLoad(actor,role)});
}
async function villageSaveAccountLook(actor,role,base){
 await villageLookCall(actor,role,'save',{base:villageAppearanceNormalize(role,base)});
 return true;
}
function villageFashionEditor(panel,role,actor,back,onSaved){
 if(role==='priest')return villageAppearanceEditor(panel,role,actor,back,onSaved);
 panel.replaceChildren();const head=node('div','','village-scene-head'),body=node('div','','village-appearance-editor village-fashion-editor');
 head.append(node('strong','옷장 · 달란트 상점'),actionButton('← 돌아가기',back,true));panel.append(head,body);panel.hidden=false;
 const preview=node('div','','village-pixel-preview'),portrait=node('img'),summary=node('p','','hint');portrait.alt='아이템 착용 미리보기';preview.append(portrait,summary);
 const balance=node('strong','달란트 확인 중','village-fashion-balance'),modes=node('div','','village-pixel-tabs'),tabs=node('div','','village-pixel-tabs'),grid=node('div','','village-fashion-grid'),actions=node('div','','village-fashion-actions'),status=node('p','','hint');
 status.setAttribute('role','status');body.append(preview,balance,modes,tabs,grid,actions,status);
 const referenceOnly=window.JPVillagePixel.referenceOnly(role);
 let data=null,look=villageLookRead(actor,role),mode=referenceOnly?'owned':'shop',slot='all',selected=null,busy=false,closed=false;
 const live=()=>!closed&&user?.id===actor&&villageAvatarRole(villageMembership)===role&&body.isConnected;
 const slots=[['all','전체'],['hair','헤어'],['top','상의·원피스'],['bottom','하의'],['shoes','신발'],['accessory','장신구']];
 const modeButtons=new Map(),slotButtons=new Map();
 for(const [id,label] of [['shop','상점'],['owned','보관함']]){const b=actionButton(label,()=>{if(busy)return;mode=id;selected=null;render();},true);modeButtons.set(id,b);modes.append(b);}
 for(const [id,label] of slots){const b=actionButton(label,()=>{if(busy)return;slot=id;selected=null;render();},true);slotButtons.set(id,b);tabs.append(b);}
 function current(){return {...(look.base||villageAppearanceLoad(actor,role)),fashion:look.fashion||{}};}
 function tryOn(id){const item=villageFashionItems[id];if(!item)return current();const equipped={...look.equipped,[item.slot]:id};return {...current(),fashion:villageFashionOwnedPatch(equipped)};}
 function rows(){
  if(!data)return [];const inventory=new Map((data.inventory||[]).map(i=>[i.id,i]));
  const list=mode==='shop'?(data.items||[]):(data.inventory||[]);
  return list.filter(i=>villageFashionItems[i.id]&&(slot==='all'||villageFashionItems[i.id].slot===slot)).map(i=>({...i,owned:mode==='owned'||i.owned||inventory.has(i.id)}));
 }
 async function reload(){const [wallet,account]=await Promise.all([readVillageWallet('catalog'),villageLookCall(actor,role)]);if(!live())return;data=wallet;look=account;render();}
 async function apply(fn,finish){
  if(busy||!live())return;busy=true;status.textContent='처리 중…';render();
  try{await fn();if(!live())return;await reload();if(!live())return;status.textContent=finish;onSaved?.();}
  catch(e){if(live())status.textContent=e?.code==='42501'?'보유 아이템과 계정 권한을 확인해 주세요.':e?.code==='40001'?'가격이 변경됐어요. 다시 확인해 주세요.':'처리하지 못했어요. 잔액과 네트워크를 확인해 주세요.';}
  finally{busy=false;if(live())render();}
 }
 function render(){
  if(!live())return;
  for(const [k,b] of modeButtons){b.setAttribute('aria-pressed',String(mode===k));b.disabled=busy;}
  for(const [k,b] of slotButtons){b.setAttribute('aria-pressed',String(slot===k));b.disabled=busy;}
  const list=rows(),chosen=list.find(i=>i.id===selected);if(!chosen)selected=null;
  portrait.src=window.JPVillagePixel.preview(role,selected?tryOn(selected):current());
  summary.textContent=referenceOnly?'기본 캐릭터 · 아이템 호환 준비 중':chosen?chosen.name+' · 착용 미리보기':'현재 코디';
  balance.textContent=data?(data.role==='teacher'?'교사 꾸미기 무료':'내 달란트 '+villageWalletNumber(data.balance)):'달란트 확인 중…';
  grid.replaceChildren();actions.replaceChildren();
  if(!data){grid.append(node('p','상품을 불러오는 중…','hint'));return;}
  if(!list.length)grid.append(node('p',mode==='owned'?'이 카테고리에 보유한 아이템이 없어요.':'판매하는 상품이 없어요.','hint'));
  for(const item of list){const meta=villageFashionItems[item.id],equipped=look.equipped?.[meta.slot]===item.id;
   const b=actionButton('',()=>{selected=item.id;render();},true),img=node('img');img.alt='';img.src=window.JPVillagePixel.preview(role,tryOn(item.id));b.setAttribute('aria-pressed',String(selected===item.id));b.disabled=busy;
   if(!referenceOnly)b.append(img);b.append(node('strong',item.name),node('small',referenceOnly?(item.owned?'보유 중 · 호환 준비 중':'호환 준비 중'):equipped?'착용 중':item.owned?'보유 중':villageWalletNumber(item.price)));grid.append(b);
  }
  if(chosen){const meta=villageFashionItems[chosen.id];
    if(chosen.owned){const isOn=look.equipped?.[meta.slot]===chosen.id;
     const btn=actionButton(isOn?'착용 해제':'착용하기',()=>void apply(()=>villageLookCall(actor,role,isOn?'unequip':'equip',isOn?{slot:meta.slot}:{item:chosen.id}),isOn?'착용을 해제했어요.':'착용했어요!'));btn.disabled=busy||(referenceOnly&&!isOn);actions.append(btn);
    }else{const btn=actionButton('구매 · '+villageWalletNumber(chosen.price),()=>{if(!confirm(chosen.name+'을(를) '+villageWalletNumber(chosen.price)+'에 구매할까요?'))return;void apply(()=>readVillageWallet('buy',chosen.id,Number(chosen.price)),'구매했어요! 보관함에서 착용할 수 있어요.');});btn.disabled=referenceOnly||busy||data.shop_open===false||Number(chosen.price)>Number(data.balance);actions.append(btn);if(data.shop_open===false)actions.append(node('p','지금은 상점 구매가 중지되었어요.','hint'));}
  }
  if(!referenceOnly){const reset=actionButton('기본 코디 변경',()=>{if(busy)return;closed=true;villageAppearanceEditor(panel,role,actor,back,onSaved);},true);reset.disabled=busy;actions.append(reset);}
 }
 head.querySelector('button')?.focus();render();
 reload().catch(()=>{if(!live())return;status.textContent='상점 연결에 실패했어요.';actions.append(actionButton('다시 시도',()=>void reload().catch(()=>{status.textContent='상점 연결을 다시 확인해 주세요.';}),true));});
}

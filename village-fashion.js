/* v0.281: owned cosmetic slots and account-wide saved looks. The server
   authorizes every save/equip; the catalogue and checkout remain authoritative. */
const villageFashionItems=Object.freeze({
 ...window.JPVillageWardrobe.mappings,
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
 const wardrobe=window.JPVillageWardrobe,api=window.JPVillagePixel;
 panel.replaceChildren();const head=node('div','','village-scene-head'),body=node('div','','village-appearance-editor ref-wardrobe');
 const backButton=actionButton('← 돌아가기',()=>{if(!busy)back();},true);head.append(node('strong','달란트 상점'),backButton);panel.append(head,body);panel.hidden=false;
 const preview=node('div','','ref-wardrobe-stage'),portrait=node('img'),left=node('div','','ref-wardrobe-stage-controls'),right=node('div','','ref-wardrobe-stage-filter'),title=node('strong','캐릭터 꾸미기','ref-wardrobe-title'),balance=node('strong','달란트 확인 중','ref-wardrobe-balance'),tabs=node('div','','ref-wardrobe-tabs'),grid=node('div','','ref-wardrobe-grid'),colorBar=node('div','','ref-wardrobe-colors'),actions=node('div','','ref-wardrobe-actions'),status=node('p','','hint');
 portrait.alt='캐릭터 착용 미리보기';status.setAttribute('role','status');
 const reset=actionButton('×',()=>{draft={...look.equipped};selected=null;render();},true),save=actionButton('✓',()=>void saveDraft(),true);
 reset.setAttribute('aria-label','미리보기 취소');save.setAttribute('aria-label','보유 아이템 착용 저장');
 const ownLabel=node('label'),ownCheck=node('input'),notLabel=node('label'),notCheck=node('input');ownCheck.type=notCheck.type='checkbox';ownCheck.checked=notCheck.checked=true;
 ownLabel.append(ownCheck,node('span','보유'));notLabel.append(notCheck,node('span','미보유'));ownCheck.onchange=notCheck.onchange=()=>{selected=null;render();};
 left.append(reset,save);right.append(ownLabel,notLabel);preview.append(left,portrait,right);body.append(preview,balance,title,tabs,grid,colorBar,actions,status);
 let data=null,look=villageLookRead(actor,role),draft={...look.equipped},slot='hair',selected=null,busy=false,loaded=false;
 const live=()=>user?.id===actor&&villageAvatarRole(villageMembership)===role&&body.isConnected;
 const tabsData=[['hair','헤어',109],['top','상의',110],['bottom','하의',111],['dress','원피스',112],['shoes','신발',113],['accessory','장신구',114],['all','전체',115]];const tabButtons=new Map();
 for(const [id,label,icon] of tabsData){const b=actionButton('',()=>{if(busy)return;slot=id;selected=null;grid.scrollTop=0;render();},true);b.append(wardrobe.icon(icon),node('small',label));b.setAttribute('aria-label',label);tabs.append(b);tabButtons.set(id,b);}
 const lookup=id=>data?.items?.find(i=>i.id===id)||data?.inventory?.find(i=>i.id===id);
 const owned=id=>!!id&&(!!data?.items?.some(i=>i.id===id&&i.owned)||!!data?.inventory?.some(i=>i.id===id));
 const avail=id=>data?.items?.some(i=>i.id===id);
 const eligible=v=>owned(v.id)?ownCheck.checked:notCheck.checked&&avail(v.id);
 function activeGroup(){return selected?wardrobe.byKey[selected.key]:null}
 function choice(group){const worn=draft[group.slot],vs=group.variants.filter(eligible);return vs.find(v=>v.id===worn)||vs.find(v=>v.id===look.equipped[group.slot])||vs.find(v=>owned(v.id))||vs.find(v=>v.color===({hair:'brown',puffer:'white',jacket:'brown',hoodie:'cream','logo-hood':'navy',knit:'beige','black-pants':'black',pleats:'cream',wide:'gray',denim:'sky',flare:'blue'}[group.key]||'brown'))||vs[0]}
 function choose(group,v){if(busy||(!group.basic&&(!v||!eligible(v))))return;selected={key:group.key,id:v?.id||null};if(group.basic)delete draft[group.slot];else draft[group.slot]=v.id;render();}
 const appearance=()=>({...look.base,fashion:villageFashionOwnedPatch(draft)});
 async function reload(preserve=false){const [wallet,account,art]=await Promise.all([readVillageWallet('catalog'),villageLookCall(actor,role),wardrobe.ready]);if(!live())return;data=wallet;look=account;loaded=art;if(!preserve)draft={...look.equipped};render();}
 async function apply(fn,success,after){if(busy||!live())return;busy=true;status.textContent='처리 중…';render();try{await fn();if(!live())return;await reload(true);if(!live())return;after?.();status.textContent=success;if(selected?.id&&owned(selected.id)&&!ownCheck.checked){ownCheck.checked=true;}onSaved?.();}catch(e){if(live())status.textContent=e?.code==='42501'?'보유 아이템과 계정 권한을 확인해 주세요.':e?.code==='40001'?'가격이 변경됐어요. 다시 확인해 주세요.':'처리하지 못했어요. 잔액 또는 연결을 확인해 주세요.';}finally{busy=false;if(live())render();}}
 async function saveDraft(){
  if(!data||busy||!loaded)return;
  const edited=Object.keys(wardrobe.slots).filter(s=>(draft[s]||null)!==(look.equipped[s]||null));
  const missing=edited.filter(s=>draft[s]&&!owned(draft[s])).map(s=>wardrobe.byId[draft[s]]?.label||'아이템');
  if(missing.length){status.textContent='아직 구매하지 않은 아이템: '+missing.join(', ');return;}
  if(!edited.length){status.textContent='현재 착용 중인 코디예요.';return;}
  await apply(async()=>{for(const s of edited){if(!live())return;if(draft[s])await villageLookCall(actor,role,'equip',{item:draft[s]});else await villageLookCall(actor,role,'unequip',{slot:s});}},'코디를 저장했어요!',()=>{draft={...look.equipped};});
 }
 function render(){
  if(!live())return;
  const previewSrc=api.preview(role,appearance());if(portrait.src!==previewSrc)portrait.src=previewSrc;balance.textContent=data?(data.role==='teacher'?'교사 꾸미기 무료':'내 달란트 '+villageWalletNumber(data.balance)):'달란트 확인 중…';
  for(const [k,b] of tabButtons){b.setAttribute('aria-pressed',String(slot===k));b.disabled=busy;if(loaded&&!b.dataset.art){b.replaceChild(wardrobe.icon(tabsData.find(t=>t[0]===k)[2]),b.firstChild);b.dataset.art='1';}}
  backButton.disabled=busy;reset.disabled=save.disabled=busy||!data||!loaded;ownCheck.disabled=notCheck.disabled=busy;
  const group=activeGroup(),v=group?.variants.find(x=>x.id===selected?.id);
  title.textContent=group?group.name+(v?' · '+v.name:''):'캐릭터 꾸미기';
  const scroll=grid.scrollTop||0;grid.replaceChildren();colorBar.replaceChildren();actions.replaceChildren();
  if(!data||!loaded){grid.append(node('p',data&&!loaded?'아이템 그림을 불러오지 못했어요.':'상품을 불러오는 중…','hint'));return;}
  const groups=wardrobe.groups.filter(g=>(slot==='all'||slot===g.slot)&&
   ((g.basic&&ownCheck.checked)||g.variants.some(eligible)));
  for(const g of groups){
   const picked=group===g&&v?v:choice(g),isOwned=!!g.basic||owned(picked?.id);
   const cell=node('article','','ref-wardrobe-card'),button=actionButton('',()=>choose(g,picked),true);
   button.setAttribute('aria-pressed',String(group===g));button.setAttribute('aria-label',g.name);button.disabled=busy;
   button.append(wardrobe.icon(g.basic?g.icon:picked.icon),node('strong',g.name),node('small',g.basic?'보유 중':isOwned?'보유 중':'✦ '+villageWalletNumber(lookup(picked.id)?.price??picked.price)));
   if((g.basic&&!draft[g.slot])||draft[g.slot]===picked?.id)button.append(node('span','✓','ref-wardrobe-tick'));
   const swatches=node('div','','ref-wardrobe-swatches');
   for(const variant of g.variants.filter(eligible)){const dot=actionButton('',()=>choose(g,variant),true);dot.setAttribute('aria-label',g.name+' '+variant.name);dot.style.setProperty('--swatch',variant.hex);dot.setAttribute('aria-pressed',String(picked?.id===variant.id));dot.disabled=busy||(!avail(variant.id)&&!owned(variant.id));swatches.append(dot);}
   cell.append(button,swatches);grid.append(cell);
  }
  if(!groups.length)grid.append(node('p',slot==='shoes'||slot==='accessory'||slot==='dress'?'해당 카테고리의 새 디자인을 준비 중이에요.':'표시할 아이템이 없어요.','hint'));
  const old=(data.inventory||[]).filter(i=>villageFashionItems[i.id]&&!wardrobe.byId[i.id]&&(slot==='all'||villageFashionItems[i.id].slot===slot));
  if(ownCheck.checked&&old.length){const legacy=node('details','','ref-wardrobe-legacy');legacy.append(node('summary','기존 보유 아이템 ('+old.length+')'));for(const i of old)legacy.append(node('p',i.name+' · 호환 준비 중','hint'));grid.append(legacy);}
  grid.scrollTop=scroll;
  if(group&&v){
   for(const variant of group.variants.filter(eligible)){const b=actionButton('',()=>choose(group,variant),true);b.style.setProperty('--swatch',variant.hex);b.setAttribute('aria-label',variant.name);b.setAttribute('aria-pressed',String(v.id===variant.id));b.disabled=busy||(!avail(variant.id)&&!owned(variant.id));colorBar.append(b);}
   if(!owned(v.id)){const item=lookup(v.id),price=item?.price;
    const buy=actionButton('구매하기'+(Number.isFinite(price)?' · '+villageWalletNumber(price):''),()=>{if(!confirm(group.name+' · '+v.name+'을(를) '+villageWalletNumber(price)+'에 구매할까요?'))return;void apply(()=>readVillageWallet('buy',v.id,price),'구매했어요! ✓를 눌러 코디를 저장하세요.');});
    buy.disabled=busy||!avail(v.id)||data.shop_open===false||!Number.isFinite(price)||price>Number(data.balance);actions.append(buy);
   }else actions.append(actionButton('착용 저장',()=>void saveDraft()));
  }else if(group?.basic){actions.append(actionButton('기본 아이템 착용',()=>void saveDraft()));}
 }
 render();reload().catch(()=>{if(live()){status.textContent='상점 연결에 실패했어요.';actions.append(actionButton('다시 시도',()=>void reload().catch(()=>{status.textContent='연결을 다시 확인해 주세요.';}),true));}});
}

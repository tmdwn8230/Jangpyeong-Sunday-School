/* v0.296: owned cosmetic slots and account-wide saved looks. The server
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
 if(look.base)return true; // Never replace a previously saved account look.
 const stored=villageAppearanceStored(actor,role);
 let preset=villagePresetFromGender(stored?.bodyPreset)||villageInitialBodyPreset(actor,role);
 if(role!=='priest'&&!preset){preset=await villageChooseInitialBodyPreset(actor,role);if(!preset)return false;}
 if(actor!==user?.id||villageAvatarRole(villageMembership)!==role)return false;
 await villageLookCall(actor,role,'init',{base:villageAppearanceNormalize(role,stored,preset||'boy')});return true;
}
async function villageSaveAccountLook(actor,role,base){
 const normalized=villageAppearanceNormalize(role,base),saved=await villageLookCall(actor,role,'save',{base:normalized});
 if(role!=='priest'&&['bodyPreset','expression'].some(k=>saved.base?.[k]!==normalized[k]))throw Error('appearance not confirmed');
 return true;
}
function villageFashionEditor(panel,role,actor,back,onSaved,mode='legacy'){
 const closet=mode==='closet',shop=mode==='shop';
 if(role==='priest')return villageAppearanceEditor(panel,role,actor,back,onSaved);
 const wardrobe=window.JPVillageWardrobe,api=window.JPVillagePixel;
 panel.replaceChildren();const head=node('div','','village-scene-head'),body=node('div','','village-appearance-editor ref-wardrobe');
 const backButton=actionButton('← 돌아가기',()=>{if(!busy)back();},true);head.append(node('strong',closet?'내 캐릭터':'달란트 상점'),backButton);panel.append(head,body);panel.hidden=false;
 const preview=node('div','','ref-wardrobe-stage'),portrait=node('img'),left=node('div','','ref-wardrobe-stage-controls'),right=node('div','','ref-wardrobe-stage-filter'),title=node('strong','캐릭터 꾸미기','ref-wardrobe-title'),balance=node('strong','달란트 확인 중','ref-wardrobe-balance'),tabs=node('div','','ref-wardrobe-tabs'),grid=node('div','','ref-wardrobe-grid'),colorBar=node('div','','ref-wardrobe-colors'),actions=node('div','','ref-wardrobe-actions'),status=node('p','','hint');
 portrait.alt='캐릭터 착용 미리보기';status.setAttribute('role','status');
 const reset=actionButton('×',()=>{draft={...look.equipped};draftBase={...(look.base||villageAppearanceLoad(actor,role))};pose='stand';previewMood=null;selected=null;status.textContent='';render();},true),save=actionButton('✓',()=>void saveDraft(),true);
 reset.setAttribute('aria-label','미리보기 취소');save.setAttribute('aria-label','보유 아이템 착용 저장');
 const ownLabel=node('label'),ownCheck=node('input'),notLabel=node('label'),notCheck=node('input');ownCheck.type=notCheck.type='checkbox';ownCheck.checked=!shop;notCheck.checked=!closet;
 ownLabel.append(ownCheck,node('span','보유'));notLabel.append(notCheck,node('span','미보유'));ownCheck.onchange=notCheck.onchange=()=>{selected=null;render();};
 left.append(reset,save);right.append(ownLabel,notLabel);if(closet||shop)right.hidden=true;if(shop)save.hidden=true;preview.append(left,portrait,right);const checkout=node('section','','ref-wardrobe-checkout');checkout.hidden=true;checkout.setAttribute('role','dialog');checkout.setAttribute('aria-modal','true');checkout.setAttribute('aria-label','선택 상품 구매 확인');const footer=node('div','','ref-wardrobe-footer');footer.append(colorBar,actions,status);const controls=node('div','','ref-avatar-options'),presetSelect=node('select'),expressionSelect=node('select'),poseSelect=node('select');
 const options=(select,label,values,change)=>{select.setAttribute('aria-label',label);for(const [id,text] of values){const o=node('option',text);o.value=id;select.append(o);}select.onchange=()=>{if(!busy){change(select.value);render();}};controls.append(select);};
 options(presetSelect,'기본 캐릭터',[['boy','남자아이'],['girl','여자아이']],v=>{draftBase.bodyPreset=v;});
 options(expressionSelect,'표정',[['smile','웃음'],['joy','기쁨'],['prayer','평온'],['greeting','밝은 인사']],v=>{draftBase.expression=v;previewMood=v;});
 options(poseSelect,'동작 미리보기',[['stand','기본 자세'],['prayer','기도'],['book','성경'],['wave','인사']],v=>{pose=v;previewMood=null;status.textContent=v==='stand'?'':'자세는 미리보기이며 기본 캐릭터와 표정은 ✓로 저장해요.';});
 if(shop)controls.hidden=true;body.append(preview,controls,balance,title,tabs,grid,footer,checkout);
 let data=null,look=villageLookRead(actor,role),draft={...look.equipped},draftBase={...(look.base||villageAppearanceLoad(actor,role))},pose='stand',previewMood=null,slot='hair',salonTab='styles',selected=null,busy=false,loaded=false,artSettled=false,accountLoaded=false;
 const live=()=>user?.id===actor&&villageAvatarRole(villageMembership)===role&&body.isConnected;
 const tabsData=[['hair','헤어',109],['top','상의',110],['bottom','하의',111],['dress','전신',112],['shoes','신발',113],['accessory','장신구',114],['all','전체',115]];const tabButtons=new Map();
 for(const [id,label,icon] of tabsData){const b=actionButton('',()=>{if(busy)return;slot=id;if(id==='hair')salonTab='styles';selected=null;grid.scrollTop=0;render();},true);b.append(wardrobe.icon(icon),node('small',label));b.setAttribute('aria-label',label);tabs.append(b);tabButtons.set(id,b);}
 const lookup=id=>data?.items?.find(i=>i.id===id)||data?.inventory?.find(i=>i.id===id);
 const owned=id=>!!id&&(!!data?.items?.some(i=>i.id===id&&i.owned)||!!data?.inventory?.some(i=>i.id===id));
 const avail=id=>data?.items?.some(i=>i.id===id);
 const eligible=v=>owned(v.id)?ownCheck.checked:notCheck.checked&&avail(v.id);
 const pending=()=>Object.values(draft).filter(id=>wardrobe.byId[id]&&!owned(id)).map(id=>({...wardrobe.byId[id],price:lookup(id)?.price}));
 function closeCheckout(){checkout.hidden=true;checkout.className='ref-wardrobe-checkout';checkout.setAttribute('aria-label','선택 상품 구매 확인');checkout.replaceChildren();}
 function promptWear(items){
  if(!live())return;
  checkout.className='ref-wardrobe-checkout ref-wear-confirm';checkout.setAttribute('aria-label','구매한 아이템 착용 확인');
  const card=node('div','','ref-wear-dialog'),heading=node('strong','구매 완료!'),question=node('p','바로 착용하시겠습니까?'),description=node('p','지금 미리보기한 코디를 적용할 수 있어요.','hint'),buttons=node('div','','ref-wear-buttons');
  const yes=actionButton('예, 바로 착용',()=>{if(busy)return;closeCheckout();void saveDraft();});
  const no=actionButton('아니요, 나중에',()=>{if(busy)return;closeCheckout();draft={...look.equipped};draftBase={...(look.base||villageAppearanceLoad(actor,role))};selected=null;status.textContent='구매했어요! 보유 아이템에서 언제든 착용할 수 있어요.';render();},true);
  const list=node('p',items.map(i=>i.label).join(' · '),'ref-wear-purchased');
  buttons.append(yes,no);card.append(heading,list,question,description,buttons);checkout.replaceChildren(card);checkout.hidden=false;
 }
 function openCheckout(){
  if(closet||busy||!data||!loaded)return;const items=pending();if(!items.length)return;
  const total=items.reduce((n,i)=>n+Number(i.price||0),0),row=node('div','','ref-checkout-head'),list=node('div','','ref-checkout-items');
  row.append(node('strong','선택한 아이템을 함께 구매할까요?'),actionButton('×',closeCheckout,true));
  checkout.replaceChildren(row,list);
  for(const i of items){const card=node('article');card.append(wardrobe.itemIcon(i,appearance()),node('strong',i.label),node('small','✦ '+villageWalletNumber(i.price)));list.append(card);}
  checkout.append(node('strong','합계 '+villageWalletNumber(total)),node('p','내 달란트 '+villageWalletNumber(data.balance)+' · 구매 후 '+villageWalletNumber(Number(data.balance)-total),'hint'));
  const pay=actionButton('구매하기',()=>{if(busy)return;closeCheckout();void apply(async()=>{const {data:wallet,error}=await client.rpc('jp_village_checkout_batch',{p_items:items.map(i=>({id:i.id,price:i.price}))});if(error)throw error;if(wallet?.items&&wallet?.inventory)data=wallet;},'구매했어요!',()=>promptWear(items));});
  pay.disabled=data.shop_open===false||items.some(i=>!Number.isInteger(i.price)||!avail(i.id))||total>Number(data.balance);checkout.append(pay);checkout.hidden=false;checkout.scrollTop=0;panel.scrollTop=0;
 }
 function activeGroup(){return selected?wardrobe.byKey[selected.key]:null}
 function choice(group){const worn=draft[group.slot],vs=group.variants.filter(eligible);return vs.find(v=>v.id===worn)||vs.find(v=>v.id===look.equipped[group.slot])||vs.find(v=>owned(v.id))||vs.find(v=>v.color===({hair:'brown',puffer:'white',jacket:'brown',hoodie:'cream','logo-hood':'navy',knit:'beige','black-pants':'black',pleats:'cream',wide:'gray',denim:'sky',flare:'blue'}[group.key]||'brown'))||vs[0]}
 function choose(group,v){if(busy||(!group.basic&&(!v||!eligible(v))))return;const mode=wardrobe.salonMode(villageFashionOwnedPatch(draft),draftBase.bodyPreset==='girl');if((group.slot==='bangs'&&!mode.bangs)||(group.slot==='haircolor'&&!mode.color))return;selected={key:group.key,id:v?.id||null};if(group.basic){delete draft[group.slot];if(group.key==='no-accessory'){delete draft.blush;delete draft.eyes;}}else{draft[group.slot]=v.id;if(group.slot==='dress'){delete draft.top;delete draft.bottom;}else if(group.slot==='top'||group.slot==='bottom')delete draft.dress;}if(group.slot==='hair'){delete draft.bangs;const m=wardrobe.salonMode(villageFashionOwnedPatch(draft),draftBase.bodyPreset==='girl');if(!m.bangs)delete draft.bangs;if(!m.color)delete draft.haircolor;}render();}
 const appearance=()=>({...draftBase,pose,previewExpression:previewMood||draftBase.expression,fashion:villageFashionOwnedPatch(draft)});
 async function reload(preserve=false){
  const [wallet,account]=await Promise.allSettled([readVillageWallet('catalog'),villageLookCall(actor,role)]);
  if(!live())return;
  if(account.status==='rejected')throw account.reason;
  look=account.value;accountLoaded=true;
  if(wallet.status==='fulfilled')data=wallet.value;else status.textContent='상품 목록 연결에 실패했어요. 기본 캐릭터는 저장할 수 있어요.';
  if(!preserve){draft={...look.equipped};draftBase={...(look.base||villageAppearanceLoad(actor,role))};}render();
 }
 async function apply(fn,success,after){if(busy||!live())return;busy=true;status.textContent='처리 중…';render();try{await fn();if(!live())return;await reload(true);if(!live())return;after?.();status.textContent=success;if(!shop&&selected?.id&&owned(selected.id)&&!ownCheck.checked){ownCheck.checked=true;}onSaved?.();}catch(e){if(live())status.textContent=e?.code==='42501'?'보유 아이템과 계정 권한을 확인해 주세요.':e?.code==='40001'?'가격이 변경됐어요. 다시 확인해 주세요.':'처리하지 못했어요. 잔액 또는 연결을 확인해 주세요.';}finally{busy=false;if(live())render();}}
 async function saveDraft(){
  if(!accountLoaded||busy)return;
  const edited=Object.keys(wardrobe.slots).filter(s=>(draft[s]||null)!==(look.equipped[s]||null));
  if(edited.length&&!data){status.textContent='아이템 저장에는 상점 연결이 필요해요.';return;}
  const missing=edited.filter(s=>draft[s]&&!owned(draft[s])).map(s=>wardrobe.byId[draft[s]]?.label||'아이템');
  if(missing.length){if(!closet)openCheckout();else status.textContent='미보유 아이템은 달란트 상점에서 구매해 주세요.';return;}
  const baseEdited=['bodyPreset','expression'].some(k=>draftBase[k]!==look.base?.[k]);
  if(!edited.length&&!baseEdited){status.textContent='현재 착용 중인 코디예요.';return;}
  await apply(async()=>{if(edited.length){const {error}=await client.rpc('jp_village_wear_batch',{p_changes:edited.map(s=>({slot:s,item:draft[s]||null}))});if(error)throw error;}if(baseEdited)await villageSaveAccountLook(actor,role,draftBase);},'코디를 저장했어요!',()=>{draft={...look.equipped};draftBase={...(look.base||villageAppearanceLoad(actor,role))};});
 }
 function render(){
  if(!live())return;
  loaded=wardrobe.isReady()||loaded;
  presetSelect.value=draftBase.bodyPreset||'boy';expressionSelect.value=draftBase.expression||'smile';poseSelect.value=pose;presetSelect.disabled=expressionSelect.disabled=poseSelect.disabled=busy||!accountLoaded;const previewSrc=api.preview(role,appearance());if(portrait.src!==previewSrc)portrait.src=previewSrc;balance.textContent=data?(data.role==='teacher'?'교사 꾸미기 무료':'내 달란트 '+villageWalletNumber(data.balance)):'달란트 확인 중…';
  for(const [k,b] of tabButtons){b.setAttribute('aria-pressed',String(slot===k));b.disabled=busy;if(loaded&&!b.dataset.art){b.replaceChild(wardrobe.icon(tabsData.find(t=>t[0]===k)[2]),b.firstChild);b.dataset.art='1';}}
  backButton.disabled=busy;reset.disabled=save.disabled=busy||!accountLoaded;ownCheck.disabled=notCheck.disabled=busy;
  const group=activeGroup(),v=group?.variants.find(x=>x.id===selected?.id);
  title.textContent=group?group.name+(v&&!group.salonType?' · '+v.name:''):'캐릭터 꾸미기';
  const scroll=grid.scrollTop||0;grid.replaceChildren();colorBar.replaceChildren();actions.replaceChildren();
  if(!data||!loaded){
   grid.append(node('p',!data?'상품 목록을 불러오는 중…':artSettled?'아이템 이미지를 불러오지 못했어요. 다시 시도해 주세요.':'아이템 그림을 불러오는 중…','hint'));
   if(!loaded)actions.append(actionButton('그림 다시 불러오기',()=>void wardrobe.retryArtwork().then(ok=>{loaded=ok;if(live())render();}),true));
   if(accountLoaded&&!data)actions.append(actionButton('상품 다시 불러오기',()=>void reload(true),true));
   return;
  }
  if(wardrobe.assetFailures().length){const retry=node('div','','ref-salon-tabs');retry.append(node('small','일부 이미지 로딩 실패'),actionButton('그림 다시 불러오기',()=>void wardrobe.retryArtwork().then(ok=>{loaded=ok;if(live())render();}),true));grid.append(retry);}
  const hairMode=wardrobe.salonMode(appearance().fashion,draftBase.bodyPreset==='girl');
  if(slot==='hair'){
   if(salonTab==='bangs'||(salonTab==='colors'&&!hairMode.color))salonTab='styles';
   const nav=node('div','','ref-salon-tabs');
   for(const [id,label] of [['styles','헤어스타일'],['colors','염색']]){const btn=actionButton(label,()=>{if(busy)return;salonTab=id;selected=null;grid.scrollTop=0;render();},true);btn.setAttribute('aria-pressed',String(salonTab===id));btn.disabled=busy||(id==='bangs'&&!hairMode.bangs)||(id==='colors'&&!hairMode.color);nav.append(btn);}
   grid.append(nav);
  }
  const groupVisible=g=>{if(g.retired||g.slot==='bangs')return false;if(slot==='hair'){
   if(salonTab==='styles')return g.slot==='hair'&&(g.salonType==='style'||g.key==='bald');
   if(salonTab==='bangs')return g.slot==='bangs'&&hairMode.bangs;
   if(salonTab==='colors')return g.slot==='haircolor'&&hairMode.color;
   return false;
  }if(slot==='all')return (g.slot!=='hair'||g.salonType==='style'||g.key==='bald')&&(g.slot!=='bangs'||hairMode.bangs)&&(g.slot!=='haircolor'||hairMode.color);return slot===(g.category||g.slot);};
  const groups=wardrobe.groups.filter(g=>groupVisible(g)&&((g.basic&&ownCheck.checked)||g.variants.some(eligible)));
  for(const g of groups){
   const picked=group===g&&v?v:choice(g),isOwned=!!g.basic||owned(picked?.id);
   const cell=node('article','','ref-wardrobe-card'),button=actionButton('',()=>choose(g,picked),true);
   button.setAttribute('aria-pressed',String(group===g));button.setAttribute('aria-label',g.name);button.disabled=busy||!!g.salonType&&!wardrobe.salonItemReady(g.basic?{slot:g.slot}:picked,appearance());
   button.append(g.basic?(g.salonType?wardrobe.salonIcon({slot:g.slot},appearance()):wardrobe.basicIcon(g,draftBase.bodyPreset)):wardrobe.itemIcon(picked,appearance()),node('strong',g.name),node('small',g.basic?'보유 중':isOwned?'보유 중':(lookup(picked.id)?.price??picked.price)===0?'무료':'✦ '+villageWalletNumber(lookup(picked.id)?.price??picked.price)));
   if((g.basic&&!draft[g.slot]&&(g.key!=='no-accessory'||(!draft.blush&&!draft.eyes)))||(!g.basic&&!!picked&&draft[g.slot]===picked.id))button.append(node('span','✓','ref-wardrobe-tick'));
   const swatches=node('div','','ref-wardrobe-swatches');
   for(const variant of (g.salonType?[]:g.variants.filter(eligible))){const dot=actionButton('',()=>choose(g,variant),true);dot.setAttribute('aria-label',g.name+' '+variant.name);dot.style.setProperty('--swatch',variant.hex);dot.setAttribute('aria-pressed',String(picked?.id===variant.id));dot.disabled=busy||(!avail(variant.id)&&!owned(variant.id));swatches.append(dot);}
   cell.append(button,swatches);grid.append(cell);
  }
  if(!groups.length)grid.append(node('p',slot==='shoes'||slot==='accessory'||slot==='dress'?'해당 카테고리의 새 디자인을 준비 중이에요.':(closet?'보유한 아이템이 없어요. 달란트 상점에서 구매할 수 있어요.':'표시할 아이템이 없어요.'),'hint'));
  const old=(data.inventory||[]).filter(i=>villageFashionItems[i.id]&&!wardrobe.byId[i.id]&&(slot==='all'||villageFashionItems[i.id].slot===slot));
  if(ownCheck.checked&&old.length){const legacy=node('details','','ref-wardrobe-legacy');legacy.append(node('summary','기존 보유 아이템 ('+old.length+')'));for(const i of old)legacy.append(node('p',i.name+' · 호환 준비 중','hint'));grid.append(legacy);}
  grid.scrollTop=scroll;
  if(group&&v&&!group.salonType){
   for(const variant of group.variants.filter(eligible)){const b=actionButton('',()=>choose(group,variant),true);b.style.setProperty('--swatch',variant.hex);b.setAttribute('aria-label',variant.name);b.setAttribute('aria-pressed',String(v.id===variant.id));b.disabled=busy||(!avail(variant.id)&&!owned(variant.id));colorBar.append(b);}
  }
  const purchases=pending();
  if(purchases.length){
   const total=purchases.reduce((sum,i)=>sum+Number(i.price||0),0);
   const buy=actionButton('구매하기 · '+villageWalletNumber(total)+(purchases.length>1?' ('+purchases.length+'개)':''),openCheckout);
   buy.disabled=busy||data.shop_open===false||purchases.some(i=>!Number.isInteger(i.price)||!avail(i.id))||total>Number(data.balance);actions.append(buy);
  }else if(group&&!shop)actions.append(actionButton(group.basic?'기본 아이템 착용':'착용 저장',()=>void saveDraft()));

 }
 const refreshArtwork=()=>{if(live())render();else document.removeEventListener?.('jp-character-assets-updated',refreshArtwork);};document.addEventListener?.('jp-character-assets-updated',refreshArtwork);render();wardrobe.ready.then(ok=>{artSettled=true;loaded=ok;if(live())render();});reload().catch(()=>{if(live()){status.textContent='상점 연결에 실패했어요.';actions.append(actionButton('다시 시도',()=>void reload().catch(()=>{status.textContent='연결을 다시 확인해 주세요.';}),true));}});
}

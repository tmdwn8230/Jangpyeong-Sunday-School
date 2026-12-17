/* v0.293: the player avatar and priest portrait are raster images only.
   The wardrobe renderer composes transparent PNG layers; no geometry is painted here. */
(() => {
 'use strict';
 const root=new URL('assets/character/',document.currentScript.src),url=f=>new URL(f+'?v=293',root).href;
 const referenceOnly=role=>['student','teacher','guardian'].includes(role);
 const wardrobe=()=>window.JPVillageWardrobe;
 const priestPreview=()=>wardrobe()?.customURL('priest/stand.png')||url('fallback/priest.png');
 const priestAtlas=()=>wardrobe()?.customURL('priest/atlas.png',true)||url('fallback/priest-atlas.png');
 window.JPVillagePixel={
  referenceOnly,
  atlas:(role,value)=>referenceOnly(role)?(wardrobe()?.composed(value?.fashion,value?.seasonal,value)?.atlas||url('fallback/default-'+(value?.bodyPreset==='girl'?'girl':'boy')+'-atlas.png')):priestAtlas(),
  preview:(role,value)=>referenceOnly(role)?(wardrobe()?.composed(value?.fashion,value?.seasonal,value)?.preview||url('fallback/default-'+(value?.bodyPreset==='girl'?'girl':'boy')+'-preview.png')):priestPreview()
 };
})();

/* v0.292: transparent PNG layers, shared head anchors; no live vector character drawing. */
(() => {
'use strict';
const groups=[{"key":"bald","slot":"hair","name":"기본 헤어","basic":true,"icon":108,"variants":[]},{"key":"crop-bangs","slot":"hair","name":"일자 앞머리","variants":[{"id":"ref-crop-bangs-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":0,"layer":0,"price":150},{"id":"ref-crop-bangs-black","color":"black","name":"흑발","hex":"#27252a","icon":1,"layer":1,"price":150},{"id":"ref-crop-bangs-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":2,"layer":2,"price":150},{"id":"ref-crop-bangs-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":3,"layer":3,"price":150},{"id":"ref-crop-bangs-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":4,"layer":4,"price":150},{"id":"ref-crop-bangs-red","color":"red","name":"레드","hex":"#a33639","icon":5,"layer":5,"price":150}]},{"key":"round-bob","slot":"hair","name":"둥근 단발","variants":[{"id":"ref-round-bob-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":6,"layer":6,"price":150},{"id":"ref-round-bob-black","color":"black","name":"흑발","hex":"#27252a","icon":7,"layer":7,"price":150},{"id":"ref-round-bob-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":8,"layer":8,"price":150},{"id":"ref-round-bob-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":9,"layer":9,"price":150},{"id":"ref-round-bob-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":10,"layer":10,"price":150},{"id":"ref-round-bob-red","color":"red","name":"레드","hex":"#a33639","icon":11,"layer":11,"price":150}]},{"key":"side-bangs","slot":"hair","name":"가르마 숏컷","variants":[{"id":"ref-side-bangs-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":12,"layer":12,"price":210},{"id":"ref-side-bangs-black","color":"black","name":"흑발","hex":"#27252a","icon":13,"layer":13,"price":210},{"id":"ref-side-bangs-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":14,"layer":14,"price":210},{"id":"ref-side-bangs-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":15,"layer":15,"price":210},{"id":"ref-side-bangs-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":16,"layer":16,"price":210},{"id":"ref-side-bangs-red","color":"red","name":"레드","hex":"#a33639","icon":17,"layer":17,"price":210}]},{"key":"slick","slot":"hair","name":"올백 숏컷","variants":[{"id":"ref-slick-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":18,"layer":18,"price":210},{"id":"ref-slick-black","color":"black","name":"흑발","hex":"#27252a","icon":19,"layer":19,"price":210},{"id":"ref-slick-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":20,"layer":20,"price":210},{"id":"ref-slick-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":21,"layer":21,"price":210},{"id":"ref-slick-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":22,"layer":22,"price":210},{"id":"ref-slick-red","color":"red","name":"레드","hex":"#a33639","icon":23,"layer":23,"price":210}]},{"key":"curl-short","slot":"hair","name":"곱슬 숏컷","variants":[{"id":"ref-curl-short-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":24,"layer":24,"price":210},{"id":"ref-curl-short-black","color":"black","name":"흑발","hex":"#27252a","icon":25,"layer":25,"price":210},{"id":"ref-curl-short-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":26,"layer":26,"price":210},{"id":"ref-curl-short-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":27,"layer":27,"price":210},{"id":"ref-curl-short-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":28,"layer":28,"price":210},{"id":"ref-curl-short-red","color":"red","name":"레드","hex":"#a33639","icon":29,"layer":29,"price":210}]},{"key":"straight-long","slot":"hair","name":"뱅 긴 생머리","variants":[{"id":"ref-straight-long-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":30,"layer":30,"price":210},{"id":"ref-straight-long-black","color":"black","name":"흑발","hex":"#27252a","icon":31,"layer":31,"price":210},{"id":"ref-straight-long-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":32,"layer":32,"price":210},{"id":"ref-straight-long-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":33,"layer":33,"price":210},{"id":"ref-straight-long-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":34,"layer":34,"price":210},{"id":"ref-straight-long-red","color":"red","name":"레드","hex":"#a33639","icon":35,"layer":35,"price":210}]},{"key":"center-long","slot":"hair","name":"가르마 긴 생머리","variants":[{"id":"ref-center-long-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":36,"layer":36,"price":210},{"id":"ref-center-long-black","color":"black","name":"흑발","hex":"#27252a","icon":37,"layer":37,"price":210},{"id":"ref-center-long-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":38,"layer":38,"price":210},{"id":"ref-center-long-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":39,"layer":39,"price":210},{"id":"ref-center-long-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":40,"layer":40,"price":210},{"id":"ref-center-long-red","color":"red","name":"레드","hex":"#a33639","icon":41,"layer":41,"price":210}]},{"key":"wave-bangs","slot":"hair","name":"뱅 긴 웨이브","variants":[{"id":"ref-wave-bangs-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":42,"layer":42,"price":210},{"id":"ref-wave-bangs-black","color":"black","name":"흑발","hex":"#27252a","icon":43,"layer":43,"price":210},{"id":"ref-wave-bangs-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":44,"layer":44,"price":210},{"id":"ref-wave-bangs-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":45,"layer":45,"price":210},{"id":"ref-wave-bangs-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":46,"layer":46,"price":210},{"id":"ref-wave-bangs-red","color":"red","name":"레드","hex":"#a33639","icon":47,"layer":47,"price":210}]},{"key":"wave-center","slot":"hair","name":"가르마 긴 웨이브","variants":[{"id":"ref-wave-center-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":48,"layer":48,"price":210},{"id":"ref-wave-center-black","color":"black","name":"흑발","hex":"#27252a","icon":49,"layer":49,"price":210},{"id":"ref-wave-center-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":50,"layer":50,"price":210},{"id":"ref-wave-center-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":51,"layer":51,"price":210},{"id":"ref-wave-center-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":52,"layer":52,"price":210},{"id":"ref-wave-center-red","color":"red","name":"레드","hex":"#a33639","icon":53,"layer":53,"price":210}]},{"key":"side-pony-bangs","slot":"hair","name":"앞머리 옆묶음","variants":[{"id":"ref-side-pony-bangs-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":54,"layer":54,"price":210},{"id":"ref-side-pony-bangs-black","color":"black","name":"흑발","hex":"#27252a","icon":55,"layer":55,"price":210},{"id":"ref-side-pony-bangs-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":56,"layer":56,"price":210},{"id":"ref-side-pony-bangs-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":57,"layer":57,"price":210},{"id":"ref-side-pony-bangs-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":58,"layer":58,"price":210},{"id":"ref-side-pony-bangs-red","color":"red","name":"레드","hex":"#a33639","icon":59,"layer":59,"price":210}]},{"key":"side-pony","slot":"hair","name":"가르마 옆묶음","variants":[{"id":"ref-side-pony-brown","color":"brown","name":"갈색","hex":"#3e3027","icon":60,"layer":60,"price":210},{"id":"ref-side-pony-black","color":"black","name":"흑발","hex":"#27252a","icon":61,"layer":61,"price":210},{"id":"ref-side-pony-caramel","color":"caramel","name":"캐러멜","hex":"#a16b41","icon":62,"layer":62,"price":210},{"id":"ref-side-pony-blond","color":"blond","name":"금발","hex":"#e9d18f","icon":63,"layer":63,"price":210},{"id":"ref-side-pony-silver","color":"silver","name":"은발","hex":"#e3e1d8","icon":64,"layer":64,"price":210},{"id":"ref-side-pony-red","color":"red","name":"레드","hex":"#a33639","icon":65,"layer":65,"price":210}]},{"key":"tank","slot":"top","name":"기본 민소매","basic":true,"icon":66,"variants":[]},{"key":"puffer","slot":"top","name":"경량 패딩","variants":[{"id":"ref-puffer-sky","color":"sky","name":"하늘","hex":"#a9cad8","icon":67,"layer":66,"price":260},{"id":"ref-puffer-pink","color":"pink","name":"핑크","hex":"#ddbac7","icon":68,"layer":67,"price":260},{"id":"ref-puffer-white","color":"white","name":"화이트","hex":"#e4e5db","icon":69,"layer":68,"price":260},{"id":"ref-puffer-cream","color":"cream","name":"크림","hex":"#d5d0a5","icon":70,"layer":69,"price":260},{"id":"ref-puffer-olive","color":"olive","name":"올리브","hex":"#8b9685","icon":71,"layer":70,"price":260}]},{"key":"jacket","slot":"top","name":"카라 재킷","variants":[{"id":"ref-jacket-brown","color":"brown","name":"브라운","hex":"#42352e","icon":72,"layer":71,"price":260},{"id":"ref-jacket-black","color":"black","name":"블랙","hex":"#232125","icon":73,"layer":72,"price":260}]},{"key":"hoodie","slot":"top","name":"무지 후드","variants":[{"id":"ref-hoodie-cream","color":"cream","name":"크림","hex":"#eee0c5","icon":74,"layer":73,"price":220},{"id":"ref-hoodie-navy","color":"navy","name":"네이비","hex":"#272c46","icon":75,"layer":74,"price":220},{"id":"ref-hoodie-gray","color":"gray","name":"그레이","hex":"#aeaaa5","icon":76,"layer":75,"price":220},{"id":"ref-hoodie-wine","color":"wine","name":"와인","hex":"#6f353c","icon":77,"layer":76,"price":220},{"id":"ref-hoodie-black","color":"black","name":"블랙","hex":"#252225","icon":78,"layer":77,"price":220}]},{"key":"logo-hood","slot":"top","name":"네이비 후드","variants":[{"id":"ref-logo-hood-navy","color":"navy","name":"네이비","hex":"#272c46","icon":79,"layer":78,"price":220},{"id":"ref-logo-hood-gray","color":"gray","name":"그레이","hex":"#aaa8a5","icon":80,"layer":79,"price":220}]},{"key":"knit","slot":"top","name":"헨리넥 니트","variants":[{"id":"ref-knit-beige","color":"beige","name":"베이지","hex":"#d4bda2","icon":81,"layer":80,"price":220},{"id":"ref-knit-brown","color":"brown","name":"브라운","hex":"#554135","icon":82,"layer":81,"price":220},{"id":"ref-knit-navy","color":"navy","name":"네이비","hex":"#32374b","icon":83,"layer":82,"price":220},{"id":"ref-knit-gray","color":"gray","name":"그레이","hex":"#77787a","icon":84,"layer":83,"price":220},{"id":"ref-knit-black","color":"black","name":"블랙","hex":"#272525","icon":85,"layer":84,"price":220}]},{"key":"shorts","slot":"bottom","name":"기본 반바지","basic":true,"icon":86,"variants":[]},{"key":"black-pants","slot":"bottom","name":"검은 긴바지","variants":[{"id":"ref-black-pants-black","color":"black","name":"블랙","hex":"#242225","icon":87,"layer":85,"price":190},{"id":"ref-black-pants-gray","color":"gray","name":"그레이","hex":"#9c9998","icon":88,"layer":86,"price":190},{"id":"ref-black-pants-cream","color":"cream","name":"크림","hex":"#e8ddc3","icon":89,"layer":87,"price":190},{"id":"ref-black-pants-beige","color":"beige","name":"베이지","hex":"#b9a790","icon":90,"layer":88,"price":190},{"id":"ref-black-pants-brown","color":"brown","name":"브라운","hex":"#584a3e","icon":91,"layer":89,"price":190}]},{"key":"pleats","slot":"bottom","name":"플리츠 스커트","variants":[{"id":"ref-pleats-cream","color":"cream","name":"크림","hex":"#e8dec7","icon":92,"layer":90,"price":180},{"id":"ref-pleats-beige","color":"beige","name":"베이지","hex":"#c8b6a0","icon":93,"layer":91,"price":180},{"id":"ref-pleats-brown","color":"brown","name":"브라운","hex":"#695044","icon":94,"layer":92,"price":180},{"id":"ref-pleats-navy","color":"navy","name":"네이비","hex":"#383d53","icon":95,"layer":93,"price":180},{"id":"ref-pleats-gray","color":"gray","name":"그레이","hex":"#a2a1a2","icon":96,"layer":94,"price":180},{"id":"ref-pleats-black","color":"black","name":"블랙","hex":"#222124","icon":97,"layer":95,"price":180}]},{"key":"wide","slot":"bottom","name":"와이드 트레이닝 팬츠","variants":[{"id":"ref-wide-gray","color":"gray","name":"그레이","hex":"#a5a4a9","icon":98,"layer":96,"price":190},{"id":"ref-wide-black","color":"black","name":"블랙","hex":"#242325","icon":99,"layer":97,"price":190}]},{"key":"denim","slot":"bottom","name":"일자 데님 팬츠","variants":[{"id":"ref-denim-sky","color":"sky","name":"연청","hex":"#8fb1d6","icon":100,"layer":98,"price":190},{"id":"ref-denim-blue","color":"blue","name":"중청","hex":"#5f8ab5","icon":101,"layer":99,"price":190},{"id":"ref-denim-navy","color":"navy","name":"진청","hex":"#394a69","icon":102,"layer":100,"price":190},{"id":"ref-denim-black","color":"black","name":"흑청","hex":"#303035","icon":103,"layer":101,"price":190}]},{"key":"flare","slot":"bottom","name":"부츠컷 데님 팬츠","variants":[{"id":"ref-flare-blue","color":"blue","name":"중청","hex":"#7892ad","icon":104,"layer":102,"price":190},{"id":"ref-flare-slate","color":"slate","name":"그레이블루","hex":"#526370","icon":105,"layer":103,"price":190},{"id":"ref-flare-navy","color":"navy","name":"진청","hex":"#323e59","icon":106,"layer":104,"price":190},{"id":"ref-flare-black","color":"black","name":"흑청","hex":"#272931","icon":107,"layer":105,"price":190}]}];
const extra={"groups":[{"key":"no-dress","name":"전신 의상 해제","slot":"dress","basic":true,"icon":116,"variants":[]},{"key":"barefoot","name":"기본 스니커즈","slot":"shoes","basic":true,"icon":117,"variants":[]},{"key":"no-accessory","name":"장신구 없음","slot":"accessory","basic":true,"icon":118,"variants":[]},{"key":"cassock","name":"수단","slot":"dress","category":"dress","variants":[{"id":"ref-cassock-black","color":"black","name":"블랙","hex":"#2b2730","icon":119,"layer":106,"price":320}]},{"key":"alb","name":"장백의","slot":"dress","category":"dress","variants":[{"id":"ref-alb-white","color":"white","name":"화이트","hex":"#f4f0ee","icon":120,"layer":107,"price":320}]},{"key":"altar-robe","name":"복사단 전례복","slot":"dress","category":"dress","variants":[{"id":"ref-altar-robe-navy","color":"navy","name":"네이비","hex":"#282d48","icon":121,"layer":108,"price":320},{"id":"ref-altar-robe-mint","color":"mint","name":"민트","hex":"#77b9af","icon":122,"layer":109,"price":320},{"id":"ref-altar-robe-red","color":"red","name":"레드","hex":"#bd3d50","icon":123,"layer":110,"price":320}]},{"key":"angel-dress","name":"천사 의상","slot":"dress","category":"dress","variants":[{"id":"ref-angel-dress-white","color":"white","name":"화이트","hex":"#f4f0ee","icon":124,"layer":111,"price":320}]},{"key":"loafers","name":"로퍼","slot":"shoes","category":"shoes","variants":[{"id":"ref-loafers-black","color":"black","name":"블랙","hex":"#262326","icon":125,"layer":112,"price":150},{"id":"ref-loafers-white","color":"white","name":"화이트","hex":"#eee9de","icon":126,"layer":113,"price":150},{"id":"ref-loafers-brown","color":"brown","name":"브라운","hex":"#80534b","icon":127,"layer":114,"price":150}]},{"key":"sneakers","name":"운동화","slot":"shoes","category":"shoes","variants":[{"id":"ref-sneakers-black","color":"black","name":"블랙","hex":"#262326","icon":128,"layer":115,"price":170},{"id":"ref-sneakers-white","color":"white","name":"화이트","hex":"#eee9de","icon":129,"layer":116,"price":170},{"id":"ref-sneakers-brown","color":"brown","name":"브라운","hex":"#80534b","icon":130,"layer":117,"price":170}]},{"key":"boots","name":"앵클 부츠","slot":"shoes","category":"shoes","variants":[{"id":"ref-boots-black","color":"black","name":"블랙","hex":"#262326","icon":131,"layer":118,"price":180},{"id":"ref-boots-white","color":"white","name":"화이트","hex":"#eee9de","icon":132,"layer":119,"price":180},{"id":"ref-boots-brown","color":"brown","name":"브라운","hex":"#80534b","icon":133,"layer":120,"price":180}]},{"key":"blush","name":"볼터치","slot":"blush","category":"accessory","variants":[{"id":"ref-blush-pink","color":"pink","name":"핑크","hex":"#e89a98","icon":134,"layer":121,"price":150}]},{"key":"eyes","name":"속눈썹 눈매","slot":"eyes","category":"accessory","variants":[{"id":"ref-eyes-brown","color":"brown","name":"브라운","hex":"#452f2b","icon":135,"layer":122,"price":150}]},{"key":"check-scarf","name":"체크 목도리","slot":"accessory","category":"accessory","variants":[{"id":"ref-check-scarf-sky","color":"sky","name":"하늘","hex":"#a6c3dd","icon":136,"layer":123,"price":180},{"id":"ref-check-scarf-navy","color":"navy","name":"네이비","hex":"#323d58","icon":137,"layer":124,"price":180},{"id":"ref-check-scarf-brown","color":"brown","name":"브라운","hex":"#a78771","icon":138,"layer":125,"price":180}]},{"key":"cross-necklace","name":"십자가 목걸이","slot":"accessory","category":"accessory","variants":[{"id":"ref-cross-necklace-wood","color":"wood","name":"브라운","hex":"#735541","icon":139,"layer":126,"price":160}]}],"seasonal":{"season-xmas-santa":{"id":"season-xmas-santa","name":"산타 전신 의상","icon":140,"layer":127},"season-xmas-reindeer-suit":{"id":"season-xmas-reindeer-suit","name":"루돌프 전신 의상","icon":141,"layer":128}}};groups.push(...extra.groups);const seasonal=extra.seasonal;
const salonData={"styles":[{"key":"double-bun","name":"양머리(뿌까머리)","price":220,"defaultBangs":"see","allowBangs":true,"back":0,"front":1},{"key":"twin-braids","name":"양갈래 땋은 머리","price":250,"defaultBangs":"side","allowBangs":true,"back":2,"front":3},{"key":"hippie-long","name":"장발 히피펌(젤리펌)","price":300,"defaultBangs":"see","allowBangs":true,"back":4,"front":5},{"key":"wave-bob","name":"단발 물결펌","price":200,"defaultBangs":"see","allowBangs":true,"back":6,"front":7},{"key":"straight-long","name":"긴 생머리","price":200,"defaultBangs":"side","allowBangs":true,"back":8,"front":9},{"key":"blunt-bob","name":"칼단발","price":180,"defaultBangs":"full","allowBangs":true,"back":10,"front":11},{"key":"layered-long","name":"레이어드컷","price":230,"defaultBangs":"see","allowBangs":true,"back":12,"front":13},{"key":"high-bun","name":"올림머리","price":200,"defaultBangs":"see","allowBangs":true,"back":14,"front":15},{"key":"pony","name":"포니테일","price":200,"defaultBangs":"side","allowBangs":true,"back":16,"front":17},{"key":"wave-pony","name":"웨이브 포니테일","price":250,"defaultBangs":"see","allowBangs":true,"back":18,"front":19},{"key":"low-bun","name":"로우번","price":200,"defaultBangs":"side","allowBangs":true,"back":20,"front":21},{"key":"two-block","name":"투블럭","price":180,"defaultBangs":"side","allowBangs":true,"back":22,"front":23},{"key":"pomade","name":"포마드","price":180,"defaultBangs":"fixed","allowBangs":false,"back":24,"front":25},{"key":"mushroom","name":"버섯머리","price":150,"defaultBangs":"full","allowBangs":true,"back":26,"front":27},{"key":"buzz","name":"반삭","price":100,"defaultBangs":"fixed","allowBangs":false,"back":28,"front":29},{"key":"bald","name":"대머리","price":0,"defaultBangs":"fixed","allowBangs":false,"back":30,"front":31},{"key":"dandy","name":"댄디컷","price":180,"defaultBangs":"see","allowBangs":true,"back":32,"front":33},{"key":"ivy","name":"아이비리그컷","price":180,"defaultBangs":"fixed","allowBangs":false,"back":34,"front":35},{"key":"leaf","name":"리프컷","price":200,"defaultBangs":"side","allowBangs":true,"back":36,"front":37}],"bangs":[{"key":"full","name":"풀뱅","price":60,"layer":38},{"key":"see","name":"시스루뱅","price":60,"layer":39},{"key":"side","name":"사이드뱅","price":60,"layer":40}],"colors":[{"key":"ash","name":"애쉬 브라운","shadow":"#413942","mid":"#5D535E","highlight":"#7E7282","end":null,"price":0},{"key":"black","name":"쿨 블랙","shadow":"#242330","mid":"#353441","highlight":"#59576A","end":null,"price":80},{"key":"platinum","name":"백금발","shadow":"#C7CEDD","mid":"#E4E7F0","highlight":"#F3F4F8","end":null,"price":80},{"key":"silver","name":"실버 애쉬","shadow":"#858997","mid":"#B4BACA","highlight":"#E2E5EF","end":null,"price":80},{"key":"lavender","name":"페일 라벤더","shadow":"#9A91BC","mid":"#BFB5E1","highlight":"#E2DAF5","end":null,"price":80},{"key":"sky","name":"스카이블루","shadow":"#7EA3C2","mid":"#B1D5ED","highlight":"#DCEEF9","end":null,"price":80},{"key":"pink","name":"소프트 쿨핑크","shadow":"#C58EA8","mid":"#E8B5CC","highlight":"#F8DCE9","end":null,"price":80},{"key":"mint","name":"밀키 민트","shadow":"#82B5AF","mid":"#B7DDD5","highlight":"#E1F3EF","end":null,"price":80},{"key":"platinum-lavender","name":"라벤더 블룸","shadow":"#C7CEDD","mid":"#E4E7F0","highlight":"#F3F4F8","end":"lavender","price":150},{"key":"platinum-sky","name":"아이스 블루","shadow":"#C7CEDD","mid":"#E4E7F0","highlight":"#F3F4F8","end":"sky","price":150},{"key":"platinum-pink","name":"핑크 미스트","shadow":"#C7CEDD","mid":"#E4E7F0","highlight":"#F3F4F8","end":"pink","price":150},{"key":"platinum-mint","name":"민트 프로스트","shadow":"#C7CEDD","mid":"#E4E7F0","highlight":"#F3F4F8","end":"mint","price":150},{"key":"ash-platinum","name":"애쉬 옴브레","shadow":"#413942","mid":"#5D535E","highlight":"#7E7282","end":"platinum","price":150},{"key":"black-platinum","name":"다크 옴브레","shadow":"#242330","mid":"#353441","highlight":"#59576A","end":"platinum","price":150}]};
const salonGroups=[
 ...salonData.styles.map(s=>({key:'salon-'+s.key,slot:'hair',name:s.name,salonType:'style',variants:[{id:'ref-salon-hair-'+s.key,name:'기본',hex:'#5D535E',price:s.price,salonType:'style',salonKey:s.key}]})),
 {key:'salon-default-bangs',slot:'bangs',name:'기본 앞머리',basic:true,salonType:'bangs',variants:[]},
 ...salonData.bangs.map(s=>({key:'salon-bangs-'+s.key,slot:'bangs',name:s.name,salonType:'bangs',variants:[{id:'ref-salon-bangs-'+s.key,name:s.name,hex:'#5D535E',price:s.price,salonType:'bangs',salonKey:s.key}]})),
 {key:'salon-ash',slot:'haircolor',name:'기본 차콜',basic:true,salonType:'color',variants:[]},
 ...salonData.colors.filter(s=>s.key!=='ash').map(s=>({key:'salon-color-'+s.key,slot:'haircolor',name:s.name,salonType:'color',variants:[{id:'ref-salon-color-'+s.key,name:s.name,hex:s.mid,price:s.price,salonType:'color',salonKey:s.key}]}))
];
groups.splice(1,0,...salonGroups);
const root=new URL('.',document.currentScript.src),assetRoot=new URL('assets/character/',root),url=f=>new URL(f+'?v=292',root).href;
const slots={hair:'refHair',bangs:'refBangs',haircolor:'refHairColor',top:'refTop',bottom:'refBottom',dress:'refDress',shoes:'refShoes',blush:'refBlush',eyes:'refEyes',accessory:'refAccessory'},byId={},byKey={};
for(const group of groups){if(group.key==='tank')group.name='기본 상의';if(group.key==='shorts')group.name='기본 하의';if(group.key==='barefoot')group.name='기본 신발';byKey[group.key]=group;for(const v of group.variants)byId[v.id]={...v,key:group.key,slot:group.slot,label:group.salonType?group.name:group.name+' · '+v.name};}
const slotByEntry=new WeakMap();
const assets={},TILE_W=288,TILE_H=496,canvas=(w,h)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c};
let manifest=null,loaded=false,revision=0,notifyTimer=0;
function assetUrl(file,fresh=false){return new URL(file+'?v=292'+(fresh?'&session='+sessionKey:''),assetRoot).href}
const sessionKey=String(Date.now()),files=new Map(),queue=[];let active=0;
const startImage=(src)=>new Promise((resolve,reject)=>{const im=new Image();let timer;const done=(err)=>{if(timer)clearTimeout(timer);im.onload=im.onerror=null;err?reject(err):resolve(im);};im.onload=()=>done();im.onerror=()=>done(Error('PNG unavailable: '+src));if(typeof setTimeout==='function')timer=setTimeout(()=>done(Error('PNG load timeout: '+src)),12000);try{im.src=src}catch(e){done(e)}});
const imageSize=im=>[im.naturalWidth||im.width,im.naturalHeight||im.height];
const validPart=im=>{const [w,h]=imageSize(im);return (w===144&&h===248)||(w===288&&h===496)||(w===72&&h===124);};
const failures=new Set(),legacyPending=new Set();
async function fetchImage(file,validate=()=>true){
 for(let attempt=0;attempt<2;attempt++){try{const im=await startImage(assetUrl(file,!!attempt));if(!validate(im))throw Error('Invalid PNG: '+file);failures.delete(file);return im;}catch(e){if(attempt)console.warn('Character asset:',file,e.message);}}
 failures.add(file);return null;
}
// Only aligned player PNGs are needed to open the salon. Large older item atlases
// are decoded page by page, and a missing optional PNG cannot lock the editor.
let loading=null;
function loadArtwork(){
 if(loading)return loading;
 loading=(async()=>{
  try{
   if(!manifest){const res=await fetch(assetUrl('manifest.json',true),{cache:'no-cache'});if(!res.ok)throw Error('manifest');const m=await res.json();if(m.version!==1||m.canvas.width!==144||m.canvas.height!==248)throw Error('asset manifest size');manifest=m;for(const [k,entry] of Object.entries(m.parts||{}))if(k.startsWith('item.')&&entry&&byId[k.slice(5)])slotByEntry.set(entry,byId[k.slice(5)].slot);}
   const required=[...new Set(manifest.requiredPngs||[])],core=required.filter(f=>!f.startsWith('hair/')&&!f.startsWith('bangs/')||f.startsWith('bangs/default-')),other=required.filter(f=>!core.includes(f)); 
   const preload=async list=>{let cursor=0;await Promise.all(Array.from({length:4},async()=>{while(cursor<list.length){const file=list[cursor++];if(files.get(file))continue;const im=await fetchImage(file,validPart);files.set(file,im);}}));};
   await preload(core);
   // The compositor can render available independent poses/looks even if a
   // different part has failed. Individual missing default parts use the fallback portrait.
   loaded=true;announce();
   await Promise.all([preload(other),...(manifest.assets.icons&&!assets.icons?[fetchImage(manifest.assets.icons).then(im=>{if(im)assets.icons=im;})]:[])]);
   announce();return true;
  }catch(e){console.warn('Character manifest:',e.message);return loaded;}
 })().finally(()=>{loading=null;});
 return loading;
}
const ready=loadArtwork();
function atlasSource(asset,id,w,h){
 if(id==null||!manifest)return null;
 const row=Math.floor(id/8),col=id%8,page=manifest.atlasPages?.[asset];
 const pageIndex=page?Math.floor(row/page.rowsPerPage):0;
 const file=page?page.files[pageIndex]:manifest.assets[asset],key=page?asset+':'+pageIndex:asset;
 if(!file)return null;
 if(!assets[key]&&!legacyPending.has(key)&&!failures.has(file)){
  legacyPending.add(key);fetchImage(file).then(im=>{if(im){assets[key]=im;announce();}}).finally(()=>legacyPending.delete(key));
 }
 return assets[key]?{im:assets[key],sx:col*w,sy:(page?row%page.rowsPerPage:row)*h}:null;
}
function announce(){revision++;cache.clear();tintTiles.clear();salonThumbs.clear();if(!notifyTimer&&typeof setTimeout==='function'){notifyTimer=setTimeout(()=>{notifyTimer=0;document.dispatchEvent?.(new Event('jp-character-assets-updated'));},45);}}
function pump(){while(active<6&&queue.length){const job=queue.shift();active++;startImage(assetUrl(job.file,true)).then(im=>{const [w,h]=imageSize(im);if(job.atlas? w===576&&[248,1240].includes(h):validPart(im)){files.set(job.file,im);announce();}else {files.set(job.file,null);console.warn('PNG canvas mismatch:',job.file,w,h);}}).catch(()=>files.set(job.file,null)).finally(()=>{active--;pump();});}}
function custom(file,atlas=false){if(!file)return null;if(!files.has(file)){files.set(file,null);queue.push({file,atlas});pump();}return files.get(file)||null;}
function customURL(file,atlas=false){const im=custom(file,atlas);return im?assetUrl(file,true):null}
function drawTile(ctx,asset,id,w,h,dx=0,dy=0){const source=atlasSource(asset,id,w,h);if(!source)return;ctx.imageSmoothingEnabled=false;ctx.drawImage(source.im,source.sx,source.sy,w,h,dx,dy,w,h)}
function drawPNG(ctx,im){ctx.imageSmoothingEnabled=false;ctx.drawImage(im,0,0,TILE_W,TILE_H);}
function fallback(ctx,entry){if(!entry?.fallback)return;const {atlas,tile}=entry.fallback;
 if(atlas!=='layers')return drawTile(ctx,atlas,tile,288,atlas==='salon'?348:496);
 const slot=slotByEntry.get(entry);
 if(!['top','bottom','dress','shoes','accessory'].includes(slot))return drawTile(ctx,atlas,tile,288,496);
 // Re-anchor legacy PNGs to the new chibi proportions. No painted geometry.
 const source=atlasSource(atlas,tile,288,496);if(!source)return;const {im,sx,sy}=source;ctx.imageSmoothingEnabled=false;
 const bands=[[0,216,0,258],[216,352,258,366],[352,496,366,496]];
 for(const [a,b,c,d] of bands)ctx.drawImage(im,sx,sy+a,288,b-a,0,c,288,d-c);
}
function drawPart(ctx,entry){if(!entry)return false;const im=custom(entry.file);if(im){drawPNG(ctx,im);return true;}fallback(ctx,entry);return false;}
const part=k=>manifest?.parts?.[k];
function pngPart(ctx,k){return drawPart(ctx,part(k))}
function icon(id){const c=canvas(100,100);c.className='ref-wardrobe-icon';c.setAttribute('aria-hidden','true');if(loaded)drawTile(c.getContext('2d'),'icons',id,100,100);return c}
const cache=new Map(),presets=['boy','girl'],expressions=['smile','joy','prayer','greeting'],poses=['stand','prayer','book','wave'];
function baseTile(g,id,preset='boy'){
 const keys={0:'body.'+preset,1:'back.boy',2:'front.boy',3:'back.girl',4:'front.girl',5:'face.'+preset+'.smile',6:'face.'+preset+'.joy',7:'face.'+preset+'.prayer',8:'face.'+preset+'.greeting',9:'top.'+preset,10:'bottom.boy',11:'bottom.girl',12:'shoes.boy',13:'shoes.girl',14:'face.alt'};
 return pngPart(g,keys[id]);
}
const salonStyles=Object.fromEntries(salonData.styles.map(s=>[s.key,s])),salonColors=Object.fromEntries(salonData.colors.map(c=>[c.key,c])),salonBangs=Object.fromEntries(salonData.bangs.map(b=>[b.key,b]));
const salonHeight={'double-bun':75,'twin-braids':162,'hippie-long':166,'wave-bob':119,'straight-long':154,'blunt-bob':113,'layered-long':145,'high-bun':75,'pony':147,'wave-pony':158,'low-bun':122,'two-block':65,'pomade':67,'mushroom':69,'buzz':64,'bald':100,'dandy':73,'ivy':66,'leaf':102};
const defaultStyles={boy:{key:'default-boy',defaultPreset:'boy',allowBangs:true,defaultBangs:'preset'},girl:{key:'default-girl',defaultPreset:'girl',allowBangs:true,defaultBangs:'preset'}};
function salonStyle(f,girl=false){const item=byId[f?.refHair];return item?.salonType==='style'?salonStyles[item.salonKey]:item?salonStyles[manifest?.legacyHairAliases?.[item.key]]||defaultStyles[girl?'girl':'boy']:defaultStyles[girl?'girl':'boy']}
function salonMode(f,girl=false){const style=salonStyle(f,girl);return {bangs:!!style?.allowBangs,color:!!style&&style.key!=='bald',style:style?.key}}
function salonConfig(f,girl=false,force=false){const item=byId[f?.refHair],style=salonStyle(f,girl);if(!style||(!force&&!item&&!f?.refBangs&&!f?.refHairColor))return null;
 const bang=style.allowBangs?(salonBangs[byId[f?.refBangs]?.salonKey]|| (style.defaultPreset?{key:'preset'}:salonBangs[style.defaultBangs])):null;
 const palette=manifest?.colors||salonColors,legacyColors={brown:'ash',black:'black',caramel:'ash',blond:'platinum',silver:'silver',red:'pink'},legacyColor=item&&!item.salonType?legacyColors[item.color]:null;
 const color=palette[byId[f?.refHairColor]?.salonKey||legacyColor]||manifest?.naturalColor||palette.ash;
 return {style,bang,color,height:manifest?.hair?.[style.key]?.height|| (style.defaultPreset?(girl?202:139):salonHeight[style.key]||140)};
}
const tintTiles=new Map();
function salonTile(ctx,entry,color,height,coloredPath){
 if(!entry)return;const supplied=custom(entry.file);const finished=color.key==='natural'?null:custom(coloredPath);if(finished){drawPNG(ctx,finished);return;}const id=entry?.fallback?.tile;
 if(!entry||!loaded)return;if(supplied&&color.key==='natural'){drawPNG(ctx,supplied);return;}
 const key=[revision,entry.file,color.key,height].join('|');let layer=tintTiles.get(key);
 if(!layer){
  layer=canvas(288,496);const g=layer.getContext('2d');if(supplied)drawPNG(g,supplied);else fallback(g,entry);
  const img=g.getImageData(0,0,288,496),d=img.data,hex=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),mix=(a,b,t)=>a.map((v,i)=>Math.round(v+(b[i]-v)*t));
  const start=[hex(color.shadow),hex(color.mid),hex(color.highlight)],endColor=(manifest?.colors||salonColors)[color.end],end=endColor?[hex(endColor.shadow),hex(endColor.mid),hex(endColor.highlight)]:start,outline=hex('#3F3A47');
  // Absolute head-relative Y, not an individual item's bounding box. All three layers share the ramp.
  for(let y=0;y<496;y++){const startAt=color.transitionStart??.35,endAt=color.transitionEnd??1,t=endColor?Math.max(0,Math.min(1,(y/(height*2)-startAt)/Math.max(.01,endAt-startAt))):0,sm=t*t*(3-2*t),pal=start.map((a,i)=>mix(a,end[i],sm));const lut=[];
   for(let v=0;v<256;v++)lut[v]=v<=26?outline:v<45?mix(outline,pal[0],(v-26)/19):v<=74?mix(pal[0],pal[1],(v-45)/29):mix(pal[1],pal[2],Math.min(1,(v-74)/46));
   for(let x=0;x<288;x++){const i=(y*288+x)*4;if(!d[i+3])continue;const col=lut[supplied?Math.round(.299*d[i]+.587*d[i+1]+.114*d[i+2]):d[i]];d[i]=col[0];d[i+1]=col[1];d[i+2]=col[2];}
  }
  g.putImageData(img,0,0);if(tintTiles.size>=48)tintTiles.delete(tintTiles.keys().next().value);tintTiles.set(key,layer);
 }
 ctx.drawImage(layer,0,0);
}
function salonLayer(ctx,config,which){if(!config||config.style.key==='bald')return;const item=config.style.defaultPreset?manifest.defaultHair[config.style.defaultPreset]:manifest.hair[config.style.key],color=config.color,make=(pattern,layer)=>pattern?.replace('{color}',color.key).replace('{layer}',layer);
 if(which==='back')salonTile(ctx,item.back_hair,color,config.height,make(item.coloredPath,'back_hair'));
 else{salonTile(ctx,item.front_hair,color,config.height,make(item.coloredPath,'front_hair'));if(config.bang){const bang=config.bang.key==='preset'?{part:item.bangs}:manifest.bangs[config.bang.key];salonTile(ctx,bang.part,color,config.height,make(bang.coloredPath,'bangs'));}}
}
const salonThumbs=new Map();
function salonItemReady(item,value={}){
 const f={...(value.fashion||{})},girl=value.bodyPreset==='girl';
 if(item.slot==='hair')f.refHair=item.id;else if(item.slot==='bangs')f.refBangs=item.id;else if(item.slot==='haircolor')f.refHairColor=item.id;
 const cfg=salonConfig(f,girl,true);if(!cfg||cfg.style.key==='bald')return true;
 const hair=cfg.style.defaultPreset?manifest?.defaultHair[cfg.style.defaultPreset]:manifest?.hair[cfg.style.key];if(!hair)return false;
 const bang=cfg.bang?.key==='preset'?hair.bangs:cfg.bang?manifest?.bangs[cfg.bang.key]?.part:null;
 return [hair.back_hair,hair.front_hair,bang].filter(Boolean).every(e=>!!files.get(e.file));
}
function salonIcon(item,value={}){
 const f={...(value.fashion||{})},girl=value.bodyPreset==='girl';
 if(item.slot==='hair')f.refHair=item.id;
 else if(item.slot==='bangs'){f.refBangs=item.id||undefined;if(!salonMode(f,girl).bangs)delete f.refHair;}
 else if(item.slot==='haircolor'){f.refHairColor=item.id||undefined;if(!salonMode(f,girl).color)delete f.refHair;}
 const cfg=salonConfig(f,girl,true)||salonConfig({},girl,true),k=[cfg.style.key,cfg.bang?.key,cfg.color.key,girl].join('|');
 let cached=salonThumbs.get(k);
 if(!cached){
  if(!salonItemReady(item,value))return icon(item.icon);
  cached=canvas(100,100);const g=cached.getContext('2d'),thumbnail=canvas(288,496),pg=thumbnail.getContext('2d');salonLayer(pg,cfg,'back');const supplied=custom(part('body.'+(girl?'girl':'boy'))?.file);if(supplied)drawPNG(pg,supplied);else drawTile(pg,'bodyVariants',cfg.style.key==='bald'?4:1,288,496);baseTile(pg,5,girl?'girl':'boy');baseTile(pg,girl?11:10);baseTile(pg,9,girl?'girl':'boy');salonLayer(pg,cfg,'front');
  const h=Math.max(220,Math.min(496,Math.max(280,cfg.height*2+8))),scale=Math.min(94/288,94/h);
  g.imageSmoothingEnabled=false;g.drawImage(thumbnail,0,0,288,h,(100-288*scale)/2,(100-h*scale)/2,288*scale,h*scale);
  if(salonThumbs.size>=80)salonThumbs.delete(salonThumbs.keys().next().value);salonThumbs.set(k,cached);
 }
 const c=canvas(100,100);c.className='ref-wardrobe-icon ref-salon-icon';c.setAttribute('aria-hidden','true');c.getContext('2d').drawImage(cached,0,0);return c;
}
function itemIcon(item,value){if(item?.salonType)return salonIcon(item,value);if(!item||!loaded)return icon(item?.icon);
 const entry=part('item.'+item.id)||part('legacy.front.'+item.id),im=custom(entry?.file);
 if(!im)return icon(item.icon);
 const c=canvas(100,100),g=c.getContext('2d'),p=canvas(288,496),pg=p.getContext('2d');if(item.slot==='hair')pngPart(pg,'legacy.back.'+item.id);drawPNG(pg,im);
 const pixels=pg.getImageData(0,0,288,496).data;let x0=288,y0=496,x1=0,y1=0;for(let y=0;y<496;y++)for(let x=0;x<288;x++)if(pixels[(y*288+x)*4+3]>8){x0=Math.min(x0,x);y0=Math.min(y0,y);x1=Math.max(x1,x);y1=Math.max(y1,y);}
 const w=x1-x0+1,h=y1-y0+1;if(w<=0||h<=0)return icon(item.icon);const scale=Math.min(90/w,90/h);g.imageSmoothingEnabled=false;g.drawImage(p,x0,y0,w,h,(100-w*scale)/2,(100-h*scale)/2,w*scale,h*scale);c.className='ref-wardrobe-icon';c.setAttribute('aria-hidden','true');return c;
}
function composed(f,eq={},opts={}){
 if(!loaded)return null;
 const hair=byId[f?.refHair],top=byId[f?.refTop],bottom=byId[f?.refBottom],dress=byId[f?.refDress],shoes=byId[f?.refShoes],blush=byId[f?.refBlush],eyes=byId[f?.refEyes],accessory=byId[f?.refAccessory],costume=seasonal[eq?.outfit];
 const preset=opts.bodyPreset==='girl'?'girl':'boy',girl=preset==='girl',requestedPose=poses.includes(opts.pose)?opts.pose:'stand',expression=expressions.includes(opts.expression)?opts.expression:'smile';
 const essential=['body.'+preset,'face.'+preset+'.'+expression,'top.'+preset,'bottom.'+preset,'shoes.'+preset,'back.'+preset,'front.'+preset,'bang.'+preset];if(essential.some(k=>!files.get(part(k)?.file)))return null;
 const phase=requestedPose==='wave'&&opts.posePhase?1:0,poseName=requestedPose==='wave'&&phase?'wave-2':requestedPose,config=salonConfig(f,girl);
 const key=[revision,preset,expression,opts.previewExpression,poseName,config?.style.key,config?.bang?.key,config?.color.key,...[hair,top,bottom,dress,shoes,blush,eyes,accessory,costume].map(i=>i?.id||'')].join('|');if(cache.has(key))return cache.get(key);
 const c=canvas(TILE_W,TILE_H),g=c.getContext('2d'),body=canvas(TILE_W,TILE_H),b=body.getContext('2d'),garment=canvas(TILE_W,TILE_H),gg=garment.getContext('2d');
 g.imageSmoothingEnabled=b.imageSmoothingEnabled=gg.imageSmoothingEnabled=false;
 const garmentItem=costume||dress||top,garmentSlot=costume||dress?'dress':'top',garmentKey=garmentItem?.id||'default-'+preset,bodyEntry=part('body.'+preset),garmentEntry=garmentItem?part('item.'+garmentItem.id):part('top.'+preset);
 const bodyPNG=custom(bodyEntry?.file),garmentPNG=custom(garmentEntry?.file);
 const posedBody=requestedPose!=='stand'?custom('poses/'+poseName+'/body_base/default-'+preset+'.png'):null;
 const posedGarment=requestedPose!=='stand'?custom('poses/'+poseName+'/'+garmentSlot+'/'+garmentKey+'.png'):null;
 // Custom pose artwork is a complete aligned body + clothing pair. Never cut or draw arms on supplied PNGs.
 const customPose=!!(posedBody&&posedGarment);
 const fallbackPose=requestedPose!=='stand'&&!bodyPNG&&!garmentPNG&&!customPose;
 const pose=customPose||fallbackPose?requestedPose:'stand',mood=opts.previewExpression&&expressions.includes(opts.previewExpression)?opts.previewExpression:requestedPose==='prayer'?'prayer':requestedPose==='wave'?'greeting':expression;
 const mask=ctx=>{ctx.save();ctx.globalCompositeOperation='destination-out';drawTile(ctx,'masks',pose==='wave'?1:0,288,496);ctx.restore()};
 const drawItem=(item,target=g)=>item&&pngPart(target,'item.'+item.id);
 // 1. Back hair
 if(!costume){if(config)salonLayer(g,config,'back');else if(hair)pngPart(g,'legacy.back.'+hair.id);else baseTile(g,girl?3:1,preset);}
 // 2. Body base. Compatibility body variants are pre-rendered PNGs, never shapes.
 if(costume)drawTile(b,'bodyVariants',costume.id.includes('reindeer')?3:2,288,496);else if(customPose)drawPNG(b,posedBody);else if(bodyPNG)drawPNG(b,bodyPNG);else{
  const variant=costume?(costume.id.includes('reindeer')?3:2):hair&&!hair.salonType?0:config&&config.style.key!=='bald'?1:4;
  drawTile(b,'bodyVariants',variant,288,496);if(fallbackPose&&!costume)mask(b);
 }
 g.drawImage(body,0,0);
 // 3. Expression; optional owned makeup is an image layer.
 if(eyes&&mood==='smile'){const own=custom(part('item.'+eyes.id)?.file);if(own){drawPNG(g,own);}else baseTile(g,14,preset);}else if(costume){g.save();g.translate(0,(girl?-36:-68)-(costume.id.includes('reindeer')?9:26));pngPart(g,'face.'+preset+'.'+mood);g.restore();}else pngPart(g,'face.'+preset+'.'+mood);
 if(blush){const own=custom(part('item.'+blush.id)?.file);if(own)drawPNG(g,own);else pngPart(g,'face.blush');}
 // 4–7. Bottom/top or dress, then shoes. Seasonal suits cover shoes and hair.
 if(!costume&&!dress){if(bottom)drawItem(bottom,gg);else baseTile(gg,girl?11:10,preset);}
 if(customPose)drawPNG(gg,posedGarment);else if(garmentPNG)drawPNG(gg,garmentPNG);else if(garmentItem)drawItem(garmentItem,gg);else baseTile(gg,9,preset);
 if(fallbackPose)mask(gg);
 g.drawImage(garment,0,0);
 if(!costume){
  if(shoes)drawItem(shoes);else{
   // Default footwear PNG includes sock/skin above the shoe. Occlude that
   // portion with the actual clothing PNG alpha, so a skirt hem remains intact.
   const footwear=canvas(TILE_W,TILE_H),fg=footwear.getContext('2d');fg.imageSmoothingEnabled=false;
   baseTile(fg,girl?13:12,preset);fg.globalCompositeOperation='destination-out';fg.drawImage(garment,0,0);
   g.drawImage(footwear,0,0);
  }
 }
 // Old pose arms are compatibility PNGs; book and hand art are already painted in the raster.
 if(fallbackPose){const id=manifest.poses.fallbackArmTiles[garmentItem?.id||'default-top']?.[poseName];drawTile(g,'poseArms',id,288,204,0,158);}
 // 8–10. Front hair, bangs, accessory.
 if(!costume){if(config)salonLayer(g,config,'front');else if(hair)pngPart(g,'legacy.front.'+hair.id);else {baseTile(g,girl?4:2,preset);pngPart(g,'bang.'+preset);}drawItem(accessory);}
 let atlasUrl=null;
 const result={preview:c.toDataURL('image/png'),get atlas(){
  if(atlasUrl)return atlasUrl;
  const a=canvas(576,1240),ag=a.getContext('2d');ag.imageSmoothingEnabled=false;
  const idle=canvas(144,248),ig=idle.getContext('2d');ig.imageSmoothingEnabled=false;ig.drawImage(c,0,0,144,248);
  function step(side,lift){const frame=canvas(144,248),fg=frame.getContext('2d');fg.imageSmoothingEnabled=false;const x=side===0?0:72,other=side===0?72:0;
   fg.drawImage(idle,0,0,144,211,0,0,144,211);fg.drawImage(idle,other,211,72,37,other,211,72,37);fg.drawImage(idle,x,211,72,37,x,211-lift,72,37);return frame;
  }
  const frames=pose==='stand'?[idle,step(0,3),idle,step(1,3),idle]:[idle,idle,idle,idle,idle];
  for(let col=0;col<4;col++)for(let row=0;row<5;row++)ag.drawImage(frames[row],col*144,row*248);
  return atlasUrl=a.toDataURL('image/png');
 }};
 if(cache.size>=24)cache.delete(cache.keys().next().value);cache.set(key,result);return result;
}
function basicIcon(group,preset){
 const id=group.key==='bald'?(preset==='girl'?4:2):group.key==='tank'?9:group.key==='shorts'?(preset==='girl'?11:10):group.key==='barefoot'?(preset==='girl'?13:12):-1;
 if(id<0||!loaded)return icon(group.icon);
 const c=canvas(100,100),g=c.getContext('2d'),part=canvas(TILE_W,TILE_H),pg=part.getContext('2d');c.className='ref-wardrobe-icon';c.setAttribute('aria-hidden','true');
 if(id===4)baseTile(pg,3);if(id===2)baseTile(pg,1);baseTile(pg,id,preset);if(id===2||id===4)pngPart(pg,'bang.'+preset);
 const rect=id===2||id===4?[0,0,288,420]:id===9?[36,252,216,160]:id===10||id===11?[60,326,168,116]:[62,410,164,86];
 const [x,y,w,h]=rect,ratio=Math.min(88/w,88/h);g.imageSmoothingEnabled=false;g.drawImage(part,x,y,w,h,(100-w*ratio)/2,(100-h*ratio)/2,w*ratio,h*ratio);return c;
}
const mappings=Object.fromEntries(Object.values(byId).map(v=>[v.id,{slot:v.slot,patch:{[slots[v.slot]]:v.id}}]));
window.JPVillageWardrobe={groups,byId,byKey,slots,seasonal,ready,icon,basicIcon,itemIcon,salonIcon,salonMode,salonData,composed,salonItemReady,retryArtwork:()=>{failures.clear();return loadArtwork()},assetFailures:()=>[...failures],mappings,customURL,assetUrl,getManifest:()=>manifest,isReady:()=>loaded};
})();

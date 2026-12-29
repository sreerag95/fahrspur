/* ---------- the junction from the air: free official photos of the German states, 20 cm for each point ---------- */
const W13=(u,l,f,x)=>b=>`${u}${u.includes('?')?'&':'?'}SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&LAYERS=${l}&STYLES=${x||''}&CRS=EPSG:3857&BBOX=${b.map(v=>v.toFixed(2)).join()}&WIDTH=1000&HEIGHT=1000&FORMAT=${f||'image/jpeg'}`;
const AIR=[ /* name, west south east north, address, whose photo */
 ['Hessen',7.77,49.39,10.24,51.66,W13('https://www.gds-srv.hessen.de/cgi-bin/lika-services/ogc-free-images.ows','he_dop20_rgb','image/jpeg','default'),'HVBG'],
 ['Bayern',8.97,47.26,13.85,50.57,W13('https://geoservices.bayern.de/od/wms/dop/v1/dop20','by_dop20c'),'Bayerische Vermessungsverwaltung, CC BY 4.0'],
 ['BW',7.51,47.53,10.5,49.79,W13('https://owsproxy.lgl-bw.de/owsproxy/ows/WMS_LGL-BW_ATKIS_DOP_20_C','IMAGES_DOP_20_RGB'),'LGL-BW, dl-de/by-2-0'],
 ['NRW',5.86,50.32,9.47,52.53,W13('https://www.wms.nrw.de/geobasis/wms_nw_dop','nw_dop_rgb','image/jpeg','default'),'Geobasis NRW'],
 ['RLP',6.11,48.96,8.51,50.94,W13('https://geo4.service24.rlp.de/wms/rp_dop20.fcgi','rp_dop20'),'LVermGeoRP, dl-de/by-2-0'],
 ['Saar',6.35,49.1,7.43,49.65,W13('https://geoportal.saarland.de/freewms/truedop','sl_dop20_rgb'),'LVGL Saarland'],
 ['Hamburg',9.7,53.38,10.34,53.75,W13('https://geodienste.hamburg.de/wms_dop_zeitreihe_unbelaubt','dop_zeitreihe_unbelaubt'),'LGV Hamburg, dl-de/by-2-0'],
 ['BB-BE',11.26,51.35,14.8,53.57,W13('https://isk.geobasis-bb.de/mapproxy/dop20c/service/wms','bebb_dop20c'),'GeoBasis-DE/LGB, dl-de/by-2-0'],
 ['Sachsen',11.86,50.16,15.06,51.69,W13('https://geodienste.sachsen.de/wms_geosn_dop-rgb/guest','sn_dop_020'),'GeoSN, dl-de/by-2-0'],
 ['Anhalt',10.56,50.93,13.15,53.04,W13('https://www.geodatenportal.sachsen-anhalt.de/wss/service/ST_LVermGeo_DOP_WMS_OpenData/guest','lsa_lvermgeo_dop20_2'),'LVermGeo LSA, dl-de/by-2-0'],
 ['Thueringen',9.88,50.2,12.65,51.65,W13('https://www.geoproxy.geoportal-th.de/geoproxy/services/DOP','th_dop'),'GDI-Th, dl-de/by-2-0'],
 ['Niedersachsen',6.3,51.29,11.61,54.24,W13('https://opendata.lgln.niedersachsen.de/doorman/noauth/dop_wms','ni_dop20'),'GeoBasis-DE/LGLN, CC BY 4.0'],
 ['MV',10.58,53.1,14.43,54.7,W13('https://www.geodaten-mv.de/dienste/adv_dop','mv_dop'),'GeoBasis-DE/MV, CC BY 4.0']];
const AE={m:new Map(),ask:new Map(),n:0,run:0,home:'',bad:{}},aeKey=(ll,hf)=>ll[0].toFixed(5)+','+ll[1].toFixed(5)+','+hf;
function aeGet(o){return new Promise((y,n)=>{if(NAT&&window.FSN>2){const id='a'+(++AE.n);AE.ask.set(id,y);nat('pic',{id,...o});setTimeout(()=>{if(AE.ask.delete(id))y(null)},12000)}else if(o.url)fetch(o.url,{signal:AbortSignal.timeout(12000)}).then(r=>r.ok&&/image/.test(r.headers.get('content-type')||'')?r.blob():null).then(b=>{if(!b)return y(null);const f=new FileReader;f.onload=()=>y(f.result);f.readAsDataURL(b)}).catch(()=>y(null));else y(null)})}
window.fsPic=(id,t)=>{const y=AE.ask.get(id);if(y){AE.ask.delete(id);y(t)}};
const aeImg=u=>new Promise(y=>{const i=new Image;i.onload=()=>y(i);i.onerror=()=>y(null);i.src=u});
/* outside its own state a service answers with an empty picture */
function aeEmpty(i){const c=document.createElement('canvas');c.width=c.height=24;const x=c.getContext('2d',{willReadFrequently:true});x.fillStyle='#fff';x.fillRect(0,0,24,24);x.drawImage(i,0,0,24,24);const d=x.getImageData(0,0,24,24).data;let w=0,s=0,q=0;for(let k=0;k<d.length;k+=4){const l=(d[k]+d[k+1]+d[k+2])/3;if(l>250||l<4)w++;s+=l;q+=l*l}const n=d.length/4;return w>n*.3||q/n-(s/n)**2<30}
async function aeLoad(ll,hf){const k=aeKey(ll,hf);if(AE.m.has(k))return AE.m.get(k);const e={st:1,ll,hf};AE.m.set(k,e);if(!navigator.onLine){AE.m.delete(k);return null}
 const X=ll[0]*111319.49,Y=Math.log(Math.tan(Math.PI/4+ll[1]*RAD/2))*6378137,h=hf/Math.cos(ll[1]*RAD),b=[X-h,Y-h,X+h,Y+h],c=AIR.filter(a=>ll[0]>a[1]&&ll[0]<a[3]&&ll[1]>a[2]&&ll[1]<a[4]).sort((a,z)=>(z[0]===AE.home)-(a[0]===AE.home)||(a[3]-a[1])*(a[4]-a[2])-(z[3]-z[1])*(z[4]-z[2]));
 for(const a of c){if(performance.now()<(AE.bad[a[0]]||0))continue;const T0=performance.now(),u=await aeGet({url:a[5](b)});if(!u){if(performance.now()-T0>9000)AE.bad[a[0]]=performance.now()+6e5;continue}const i=await aeImg(u);if(!i||aeEmpty(i))continue;AE.home=a[0];Object.assign(e,{st:2,img:i,src:a[0],by:a[6],data:u});logx('aerial photo',a[0],Math.round(u.length/1366)+' KB');return e}
 /* no free photo: Apple's satellite picture, for now only and not kept */
 const u=await aeGet({lat:ll[1],lon:ll[0],m:hf*2});const i=u&&await aeImg(u);if(i){Object.assign(e,{st:2,img:i,src:'Apple',by:'Apple Maps'});return e}
 e.st=3;setTimeout(()=>AE.m.delete(k),60000);return null}
const aeAt=(R,m)=>{const mw=isMw(R,m.d),f=R.toLL(R.at(Math.max(0,m.d-(mw?40:6))));return [f,mw?300:110]};
const aeOf=(R,m)=>{if(!cfg.air)return null;const[f,h]=aeAt(R,m),e=AE.m.get(aeKey(f,h));return e?.st===2?e:null};
/* the photo laid on the ground of the preview: every line of the screen is one distance */
function aeGround(x,R,m,e,w,h,ex,ey,sn,cs,hgt,sp,cp,f,cy,hd){const N=1400;if(e.k!==m.d+'|'+hd.toFixed(3)||!e.o){const o=e.o||document.createElement('canvas');o.width=o.height=N;const g=o.getContext('2d'),s=N/(2*e.hf);g.setTransform(1,0,0,1,0,0);g.fillStyle='#6d7a68';g.fillRect(0,0,N,N);g.translate(N/2,N/2);g.rotate(-hd);g.drawImage(e.img,-N/2,-N/2,N,N);e.o=o;e.k=m.d+'|'+hd.toFixed(3);e.s=s}
 const c=R.toXY(e.ll),dx=c[0]-ex,dy=c[1]-ey,z0=dx*sn+dy*cs,r0=dx*cs-dy*sn,s=e.s;x.imageSmoothingQuality='high';for(let y=0;y<h;y+=1){const t=(cy-y-.5)/f,q=sp-t*cp;if(q<=.02)continue;const z=hgt*(cp+t*sp)/q,d=z*cp+hgt*sp;if(z>e.hf*2.6)continue;const mp=d/f,sy=N/2-(z-z0)*s,sw=w*mp*s,sx=N/2+(-w/2*mp-r0)*s;const hh=Math.max(1,mp*d/hgt*s);if(sy<0||sy>N-1)continue;x.drawImage(e.o,sx,Math.min(N-hh,sy),sw,Math.min(hh,8),0,y,w,1.6)}
 return true}
/* fetch ahead: the next junctions while driving, all difficult ones when planning, kept with the saved trip */
async function aeAhead(R,s){if(!cfg.air||AE.run>1||!R)return;const L=turnsOf(R).filter(m=>m.d>s&&m.d<s+4000).slice(0,3);for(const m of L){const[f,h]=aeAt(R,m);if(!AE.m.has(aeKey(f,h))){AE.run++;aeLoad(f,h).finally(()=>AE.run--);return}}}
async function aeTrip(R){if(!cfg.air||R._air||!navigator.onLine)return;R._air=true;const H=hards(R),L=[...H,...turnsOf(R).filter(m=>!H.includes(m))].slice(0,36);let i=0;await Promise.all([0,1].map(async()=>{while(i<L.length){const m=L[i++];if(route!==R)return;await aeLoad(...aeAt(R,m)).catch(()=>{});if(i===1||H.includes(m)&&mode==='plan'&&route===R)rehearse(R,true)}}));R._airs=L.map(m=>{const[f,h]=aeAt(R,m),e=AE.m.get(aeKey(f,h));return e?.data?[f,h,e.src,e.by,e.data]:null}).filter(Boolean);if(R.id){const t=(await Trips.all().catch(()=>[])).find(t=>t.id===R.id);if(t){t.air=R._airs;Trips.put(t).catch(()=>{});logx('aerial photos kept',t.air.length)}}if(AE.m.size>90)for(const k of[...AE.m.keys()].slice(0,AE.m.size-90))AE.m.delete(k)}
function aeBack(L){(L||[]).forEach(([f,h,src,by,data])=>{const k=aeKey(f,h);if(!AE.m.has(k))aeImg(data).then(i=>i&&AE.m.set(k,{st:2,ll:f,hf:h,img:i,src,by,data}))})}

// all towns and villages of Germany and the larger ones of its neighbours: name, position, size
import fs from 'fs'
const H=['https://overpass-api.de/api/interpreter','https://overpass.private.coffee/api/interpreter','https://overpass.kumi.systems/api/interpreter'];
async function ask(q){for(let i=0;i<9;i++){try{const r=await fetch(H[i%3],{method:'POST',headers:{'user-agent':'fahrspur-place-list'},body:new URLSearchParams({data:q}),signal:AbortSignal.timeout(280000)});if(r.ok){const j=await r.json();if(j.elements?.length)return j.elements}console.log(r.status)}catch(e){console.log(String(e))}await new Promise(y=>setTimeout(y,15000))}throw 'no answer'}
const out=[],seen=new Set(),K={city:0,town:1,suburb:2,village:3};
const put=L=>{for(const e of L){const t=e.tags;if(!t?.name||t.name.length<3||/[|;]/.test(t.name))continue;const k=t.name+'|'+e.lat.toFixed(2)+'|'+e.lon.toFixed(2);if(seen.has(k))continue;seen.add(k);out.push([t.name,e.lat.toFixed(4),e.lon.toFixed(4),K[t.place],Math.round((parseInt(t.population)||0)/1000)].join('|'))}};
put(await ask('[out:json][timeout:270];area["ISO3166-1"="DE"][admin_level=2]->.a;node[place~"^(city|town)$"][name](area.a);out;'));console.log(out.length);
for(let la=47.2;la<55.1;la+=1.6)for(let lo=5.8;lo<15.1;lo+=2.4)try{put(await ask(`[out:json][timeout:200];area["ISO3166-1"="DE"][admin_level=2]->.a;node[place~"^(village|suburb)$"][name](${la},${lo},${la+1.6},${lo+2.4})(area.a);out;`).catch(e=>{if(la>47.3&&lo>6&&lo<14)throw e;return []}));console.log(la.toFixed(1),lo.toFixed(1),out.length)}catch(e){console.log('part missing',la,lo,e)}
fs.writeFileSync('towns.txt',out.join('\n'));

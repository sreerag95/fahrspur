/* ---------- 6.2: parking. Rules first, so that the answer never rests on the AI alone ---------- */
const hm2=x=>{const m=/^(\d{1,2})[:.]?(\d{2})?$/.exec(String(x||'').trim());return m&&+m[1]<25?+m[1]*60+(+m[2]||0):null};
/* public holidays of all Germany: "werktags" does not count on them */
function holiday(d){const y=d.getFullYear(),a=y%19,b=Math.floor(y/100),c=y%100,e=(19*a+b-Math.floor(b/4)-Math.floor((b-Math.floor((b+8)/25)+1)/3)+15)%30,f=(32+2*(b%4)+2*Math.floor(c/4)-e-c%4)%7,g=e+f-7*Math.floor((a+11*e+22*f)/451)+114,E=new Date(y,Math.floor(g/31)-1,g%31+1),n=Math.round((new Date(y,d.getMonth(),d.getDate(),12)-new Date(E.getFullYear(),E.getMonth(),E.getDate(),12))/864e5),k=(d.getMonth()+1)*100+d.getDate();return[101,501,1003,1225,1226].includes(k)||[-2,1,39,50].includes(n)}
/* does the time under a sign hold now? */
function sgOn(g,t){const m=t.getHours()*60+t.getMinutes(),a=hm2(g.from),b=hm2(g.to),D=g.days?.length?g.days:null,day=x=>{const w=x.getDay();return(!D||D.includes(w))&&!(g.workdays_only&&(w===0||holiday(x)))};if(a==null||b==null||a===b)return day(t);if(a<b)return m>=a&&m<b&&day(t);if(m>=a)return day(t);if(m<b){const y=new Date(t);y.setDate(y.getDate()-1);return day(y)}return false}
/* what holds at the moment t: 'no', 'cond' or 'free', with the reason */
function pkAt(L,t,o){let r={k:null,why:''};const no=w=>{if(r.k!=='no')r={k:'no',why:w}},ok=(k,w,x)=>{if(r.k==='no')return;if(!r.k||k==='cond')r={k,why:w,...x}};
 for(const g of L){const on=sgOn(g,t),ar=g.arrow==='start'?o.side!=='before':g.arrow==='end'?o.side!=='after':true,me=!g.only||g.only==='all'||g.only==='electric'&&o.ev||g.only==='residents'&&o.res;
  if(/^(no_stop|no_park|taxi|bus|fire)$/.test(g.kind)){if(!ar)continue;if(!on){ok('free','The ban does not hold at this time');continue}
   if(g.kind==='no_stop'){no('No stopping at all');continue}if(g.kind==='fire'){no('Fire brigade access: always free');continue}if(g.kind==='taxi'){no('Only for taxis');continue}if(g.kind==='bus'){no('Bus stop: 15 metres before and after stay free');continue}
   if(g.free_for==='disc'&&g.max_minutes)ok('cond','With parking disc',{disc:true,max:g.max_minutes});else if(g.free_for==='ticket')ok('cond','With a ticket from the machine',{ticket:true,max:g.max_minutes||0});else if(g.free_for==='residents'&&o.res||g.free_for==='electric'&&o.ev)ok('free','Allowed for you');else no(g.free_for==='residents'?'Only residents with a permit may park':'No parking. Up to 3 minutes, or to load, is allowed');continue}
  if(g.kind==='park'){if(!ar)continue;if(!on){ok('free','Outside the times on the sign');continue}if(!me){no(g.only==='residents'?'Only for residents with a permit':g.only==='disabled'?'Only with a blue disabled permit':g.only==='electric'?'Only for electric cars with an E number plate':g.only==='customers'?'Private: only for customers':'Only for '+g.only);continue}
   if(g.disc)ok('cond','With parking disc',{disc:true,max:g.max_minutes||0});else if(g.ticket)ok('cond','With a ticket from the machine',{ticket:true,max:g.max_minutes||0});else ok(g.max_minutes?'cond':'free',g.max_minutes?'For a limited time':'Parking is allowed',{max:g.max_minutes||0});continue}
  if(g.kind==='living'){ok('mark','Only inside marked parking places');continue}}
 return r}
const at2=(t,n)=>{const d=new Date(t);d.setMinutes(d.getMinutes()+n);return d};
function pkRule(L,t,o={}){L=(L||[]).filter(g=>g&&g.kind);if(!L.length)return {k:'none'};const r=pkAt(L,t,o);if(!r.k)return {k:'none'};if(r.k==='no'||r.k==='mark'){const q={...r};if(r.k==='no'){for(let i=10;i<=24*60;i+=5)if(pkAt(L,at2(t,i-t.getMinutes()%5),o).k!=='no'){q.from=at2(t,i-t.getMinutes()%5);break}}return q}
 const q={...r},step=i=>at2(t,i-t.getMinutes()%5);let end=null,then=null;for(let i=5;i<=48*60;i+=5){const x=pkAt(L,step(i),o);if(x.k==='no'){end=step(i);break}if(!then&&r.k==='free'&&x.k==='cond')then={at:step(i),...x}}
 if(r.disc){const d=new Date(t);d.setSeconds(0,0);d.setMinutes(d.getMinutes()<30&&d.getMinutes()>0?30:d.getMinutes()===0?0:d.getMinutes()===30?30:60);q.set=d}
 if(r.max){const e=at2(q.set||t,r.max),x=pkAt(L,e,o);if(x.k==='cond'||x.k==='no'){if(!end||e<end)end=e}else{q.after=1;for(let i=5;i<=24*60;i+=5){const z=at2(e,i),y=pkAt(L,z,o);if(y.k!=='free'){if(!end||z<end){if(y.k==='no')end=z;else then={at:z,...y}}break}}}}
 q.end=end;q.then=then;return q}
/* the sign reader's answer and the rules must agree; otherwise the answer is: not sure */
function pkJudge(j,t,o){const L=(j?.signs||[]).map(g=>({...g,days:(g.days||[]).filter(d=>d>=0&&d<7)})),r=pkRule(L,t,o),bad=[];if(!j)return {v:'unsure',why:['I could not read a sign.'],r};if(!j.readable)bad.push('Part of the signs cannot be read.');if(L.some(g=>g.kind==='other'))bad.push('There is a sign that I do not know well enough.');
 const need=L.some(g=>/^(start|end)$/.test(g.arrow)&&/^(no_stop|no_park|park)$/.test(g.kind));if(need&&!o.side)return {v:'side',r,L};
 let v=r.k==='no'?'no':r.k==='free'||r.k==='cond'?'yes':r.k==='mark'?'mark':'unsure';if(v==='unsure'&&!bad.length)bad.push('I found no parking sign in the picture.');
 /* with an arrow only the driver knows the side, so the AI's own verdict does not count then */
 if(!need&&(v==='yes'||v==='mark')&&(j.answer==='no'||j.answer==='unsure'))bad.push('My two checks do not agree.');if(!need&&v==='no'&&j.answer==='yes')bad.push('My two checks do not agree.');if((v==='yes'||v==='mark')&&bad.length)v='unsure';if(v==='no'&&bad.length&&j.answer==='yes')v='unsure';return {v,r,L,why:bad,arrow:need}}

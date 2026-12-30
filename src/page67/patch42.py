# 6.7: one voice, and every sentence in one breath
import re
s=open('app_ios.html').read()
def r(a,b,n=1):
    global s
    assert s.count(a)==n,(s.count(a),a[:120]);s=s.replace(a,b)
i=s.index("const parts=P=>cfg.acc==='flow'");j=s.index("\n",i)
s=s[:i]+r'''/* A sentence is spoken in one breath, by one person: the German name stands inside the English sentence with a mark for its language.
   Said in two pieces it sounded glued. Each entry: language, plain words, words for the voice, how it begins */
const parts=P=>{const U=[];let c=null;const end=()=>{if(c&&/[\p{L}\p{N}]/u.test(c.x)){if(!/[.?!]$/.test(c.w))c.w=c.w.replace(/[,;:\s]+$/,'')+'.';U.push(['en-IN',c.x,c.w,c.a])}c=null};
 for(const p of P){let[l,x,w,a]=natural(p);w=w.replace(/\bthreeD\b/g,'three D');if(cfg.acc==='flow')a='de';const S1=w.split(/(?<=[.?!])\s+(?=[\p{L}\p{N}])/u);S1.forEach((q,k)=>{q=q.trim();if(!q)return;if(k||c&&/[.?!]$/.test(c.w))end();
  // very long lists breathe at a comma
  const Q=q.length>120?q.match(/.{40,110}?[,;:](?= )|.+$/g).map(z=>z.trim()):[q];Q.forEach((z,n)=>{if(n)end();if(!c)c={x:z,w:z,a,b:a};else{c.x+=(/^[,.]/.test(z)?'':' ')+z;if(a===c.b)c.w+=(/^[,.]/.test(z)?'':' ')+z;else{c.w+=/^[,.]/.test(z)?z:` </${c.b}><${a}> ${z}`;if(!/^[,.]/.test(z))c.b=a}}})})}end();return U};
/* the words at each turn of a trip, made before the drive: then the voice never has to hurry */
function tripWords(R){const o=[];try{let q=0;for(let k=0;k<45;k++){const[m,n]=next(R,q);if(!m)break;const low=x=>x?x[0].toLowerCase()+x.slice(1):'',body=[sentence(m,true),saidTarget(m)].filter(Boolean).join(' '),ln=laneTip(R,m,true);if(m.type!=='lane'&&body){const full0=body+(n&&n.d-m.d<180&&n.type!=='arrive'?'. '+t().then+low(sentence(n)):'');o.push((m.type==='turn'&&cfg.lang!=='de'&&R.jx&&lightAt(R,m)?'At the traffic light, '+low(full0):full0)+(ln?'. '+ln:''))}q=m.d+1}}catch(e){logx('trip words',String(e).slice(0,120))}return o}
function tripVoice(R){if(!NAT||cfg.mute||!R||R.free||R.tw===cfg.voice+cfg.acc)return;R.tw=cfg.voice+cfg.acc;const P=tripWords(R).flatMap(x=>parts(pieces(x)));if(P.length)nat('prep',{p:P,sid:+cfg.voice,later:true});logx('voice for the trip',P.length+' sentences')}'''+s[j:]
r("else o.push([l,fix(x.replace(/^[,.]\\s*/,''),l)])}return o}","else{/* the comma or full stop behind a name belongs to the name */const z=x.match(/^[,.;:!?]/)?.[0];if(z&&q&&!/[,.;:!?]$/.test(q[1]))q[1]+=z;o.push([l,fix(x.replace(/^[,.;:!?]\\s*/,''),l)])}}return o}")
r('<option value="-1">Apple voice</option>','')
r("function begin(r,sim){","function begin(r,sim){setTimeout(()=>tripVoice(route),400);")
r("async function prepTrip(R,quiet){","async function prepTrip(R,quiet){tripVoice(R);")
r("setInterval(look,60000);if(!cfg.a65)","setInterval(look,60000);if(!cfg.v67){cfg.v67=1;cfg.voice='0';save()}if(!cfg.a65)")
r("window.__fs={","window.__fs={parts,pieces,tripWords,tripVoice,")
s=s.replace("Yatra version 6.6","Yatra version 6.7")
open('app_ios.html','w').write(s)

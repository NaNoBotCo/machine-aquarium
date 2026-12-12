/* The tank in three dimensions. The page's own clock and counts are unchanged (tick, seek, spawn in index.html);
   here the fish get a depth, a body that turns, and a camera. Rive draws them: rive/sea.as, published to sea/sea.riv.
   Without WebGL2, with reduced motion, or if the file does not arrive, the flat tank stays. */
'use strict';
(()=>{
const BASE=new URL('.',document.currentScript.src).href,Q=new URLSearchParams(location.search);
if(RM||Q.has('flat')||(navigator.connection&&navigator.connection.saveData))return;
const FLOOR=-.70,HALF=.32492,D0=1/HALF,PHONE=matchMedia('(pointer:coarse)').matches&&Math.min(screen.width,screen.height)<800;
const clamp=(v,a,b)=>v<a?a:v>b?b:v,lerp=(a,b,k)=>a+(b-a)*k,smooth=(a,b,v)=>{const k=clamp((v-a)/(b-a),0,1);return k*k*(3-2*k)},wrap=a=>{while(a>Math.PI)a-=2*Math.PI;while(a<-Math.PI)a+=2*Math.PI;return a},R=(a,b)=>a+Math.random()*(b-a);

/* ---------- numbers as text: six bits a character ---------- */
const BUF=new Uint8Array(90000);let bp=0;const TD=new TextDecoder();
const one=v=>{BUF[bp++]=48+(v&63)},two=(v,a,b)=>{const q=Math.round(clamp((v-a)/(b-a),0,1)*4095)||0;BUF[bp++]=48+(q>>6);BUF[bp++]=48+(q&63)},
 three=(v,a,b)=>{const q=Math.round(clamp((v-a)/(b-a),0,1)*262143)||0;BUF[bp++]=48+(q>>12);BUF[bp++]=48+(q>>6&63);BUF[bp++]=48+(q&63)},take=()=>TD.decode(BUF.subarray(0,bp));
const rgb=c=>c[0]==='#'?hx(c).map(v=>v/255):c.match(/\d+/g).map(v=>v/255);

/* ---------- bodies, once ---------- */
const MARKS=['stripe','spots','bar','chevron','saddle','twobars','ocellus','belly','mask','dash','collar','grid','membrane','none'];
const KIND={'Chrome string, no Chrome':1,headless:2,datacentre:3,rest:4};
function stat(){bp=0;one(PHONE?1:4);for(const sp of SPS){const M=morph(sp),g=VK.guide[sp],gs=M.gut.reduce((a,b)=>a+b,0)||1,hm=Math.max(...g.hours,1),dm=Math.max(...g.daily,1);
 rgb(col(sp)).forEach(v=>two(v,0,1));one(KIND[sp]||0);two(M.h,0,.5);two(M.hp,0,.5);two(sp==='datacentre'?.35:SNOUT[fam(sp)],0,2);two(M.ue,0,1);two(M.fork||0,0,1);one(MARKS.indexOf(MARK[sp]));two(Math.max(M.h*1.15,.085),0,.5);two(M.pace,0,2);
 two(M.heart[0],-.5,.5);two(-M.heart[1],-.5,.5);two(M.heart[2],-.5,.5);const e=M.eye||[0,0,0];two(e[0],-.5,.5);two(-e[1],-.5,.5);two(e[2],-.5,.5);
 M.gut.forEach(v=>two(v/gs,0,1));g.hours.forEach(v=>two(v/hm,0,1));g.daily.forEach(v=>two(Math.sqrt(v/dm),0,1))}return take()}

/* ---------- the ground: 93 days across, 24 hours deep, for everyone or for the caller in focus ---------- */
let groundOf;function ground(){if(groundOf===FOCUS)return null;groundOf=FOCUS;const n=DAYS.length*24,h=new Float64Array(n);for(const sp of FOCUS?[FOCUS]:SPS){const a=CL.sp[sp].h;for(let i=0;i<n;i++)h[i]+=a[i]||0}
 const mx=Math.max(...h,1);bp=0;(FOCUS?rgb(col(FOCUS)):[.36,.72,.74]).forEach(v=>two(v,0,1));for(let i=0;i<n;i++)two(Math.sqrt(h[i]/mx),0,1);return take()}

/* ---------- camera ---------- */
const CAM={from:0,lift:0,yaw:0,pitch:.08,dist:D0,vy:0,vp:0,oy:0,op:0,held:false,at:-99},C={};
function camera(dt,T){if(!CAM.held){CAM.oy+=CAM.vy*dt;CAM.op+=CAM.vp*dt;const f=Math.exp(-dt*2.2);CAM.vy*=f;CAM.vp*=f;
  if(T-CAM.at>6){CAM.oy=wrap(CAM.oy);const k=1-Math.exp(-dt*.55);CAM.oy-=CAM.oy*k;CAM.op-=CAM.op*k}}
 CAM.op=clamp(CAM.op,-.12,.28);const sway=RP.calm?.12:.17;/* it opens from far off and to one side; with a caller in focus the view lifts to show its ground */
 const k=CAM.from?smooth(0,5.5,T-CAM.from):0;CAM.lift+=((FOCUS?.10:0)-CAM.lift)*Math.min(1,dt*1.1);CAM.dist=lerp(4.6,D0,k);CAM.yaw=CAM.oy+sway*Math.sin(T*(RP.calm?.055:.085))-1.05*(1-k);CAM.pitch=Math.min(.42,.075+.035*Math.sin(T*.06+1)+CAM.op+CAM.lift+.12*(1-k));
 const cp=Math.cos(CAM.pitch),e=[CAM.dist*Math.sin(CAM.yaw)*cp,CAM.dist*Math.sin(CAM.pitch),CAM.dist*Math.cos(CAM.yaw)*cp],f=e.map(v=>-v/CAM.dist),l=Math.hypot(f[0],f[2]),r=[-f[2]/l,0,f[0]/l],u=[-r[2]*f[1],r[2]*f[0]-r[0]*f[2],r[0]*f[1]];
 C.e=e;C.f=f;C.r=r;C.u=u;C.a=TW/TH}
function project(x,y,z){const a=x-C.e[0],b=y-C.e[1],c=z-C.e[2],d=a*C.f[0]+b*C.f[1]+c*C.f[2];if(d<.1)return [-999,-999,d];
 return [(1+(a*C.r[0]+b*C.r[1]+c*C.r[2])/(d*HALF*C.a))*TW/2,(1-(a*C.u[0]+b*C.u[1]+c*C.u[2])/(d*HALF))*TH/2,d]}
/* the point under a place on the screen, on the sheet of water that faces the viewer */
function under(px,py,back=0){const nx=(px/TW*2-1)*HALF*C.a,ny=(1-py/TH*2)*HALF,d=[0,1,2].map(i=>C.f[i]+C.r[i]*nx+C.u[i]*ny),k=CAM.dist+back;return [0,1,2].map(i=>C.e[i]+d[i]*k)}
const halfAt=z=>C.a*(D0-Math.min(z,1.5))/D0;

/* ---------- places ---------- */
const feedSize=()=>Math.min(.255,C.a/3*.46),feedW=f=>((f+.5)/3-1)*C.a;
const flatSpawn=spawn;let FOOD=[],AIR=[],SPK=[],RNG=[];
spawn=function(sp,h,i){const n=CR.length;flatSpawn(sp,h,i);const c=CR[n],e=RP.ent[sp];if(!c)return;if(e.z===undefined)e.z=R(-1.5,.75);c.z0=clamp(e.z+R(-.28,.28)*(1.15-ETH[sp].cohesion),-1.8,.95);c.big=rday().mins[sp][i]>=300&&!RP.calm};
/* a fish arrives from the page's clock with a place on the screen; give it one in the water */
function settle(c){const a=TW/TH,S=feedSize(),an=R(0,6.283),rr=R(.62,1.15)*S;c.z0??=R(-1.4,.5);c.p=[(c.x/TW*2-1)*a*(D0-c.z0)/D0,clamp(1-c.y/TH*2,-.42,.82),c.z0];c.y0=clamp(1-c.lane/TH*2,-.30,.74)+R(-.06,.06);
 c.T=[feedW(c.f)+Math.cos(an)*rr,FLOOR+R(.55,1.55)*S,Math.sin(an)*rr];c.an=an;const d=Math.sign(feedW(c.f)-c.p[0])||1;c.yaw=d>0?R(-.3,.3):Math.PI+R(-.3,.3);c.pit=0;c.w=0;c.wp=0;c.u=.2;c.tail=c.ph;c.th=R(0,6.283);
 if(c.big){c.swirl=R(3.5,6.5);c.sr=R(.30,.62);c.sy=R(-.36,.62)}}

/* ---------- swimming: a fish moves only where it points, turns no faster than its body allows, beats its tail for its speed ---------- */
function swim(c,dt,T,SC){const M=ETH[c.sp],k=KIND[c.sp],p=c.p,S=feedSize(),calm=RP.calm?.58:1;let t,near=1,U=.42*M.pace*calm;c.wa+=dt*(.45+M.rare*1.8);
 if(c.pel&&(c.pel.gone||!FOOD.includes(c.pel)))c.pel=null;
 if(c.pel){t=c.pel.p;U*=1.35}
 else if(c.st==='in'&&c.swirl>0){c.swirl-=dt;const cx=clamp(feedW(c.f),-C.a*.55,C.a*.55),cz=-.35,x=p[0]-cx,z=p[2]-cz,r=Math.hypot(x,z)+1e-4,want=c.sr*(1-.25*c.sy),out=(want-r)*1.6;t=[p[0]+(-z/r+x/r*out)*.5,p[1]+(c.sy-p[1])*.5,p[2]+(x/r+z/r*out)*.5];U*=1.5}
 else if(c.st==='in'){const w=smooth(1.25,.30,Math.abs(c.T[0]-p[0]));t=[c.T[0],lerp(c.y0,c.T[1],w),lerp(c.z0,c.T[2],w)];const d=Math.hypot(c.T[0]-p[0],c.T[1]-p[1],c.T[2]-p[2]);near=clamp(d/.42,.28,1);
  if(d<.34)c.close=(c.close||0)+dt;
  if(c.deny&&d<S*1.25){c.st='out';c.yaw+=Math.PI*.6*(Math.random()<.5?-1:1);c.w=0;for(let j=0;j<7&&SPK.length<300;j++)SPK.push({p:[...p],v:[R(-.4,.4),R(0,.5),R(-.4,.4)],l:1,c:16})}
  else if(d<.075||c.close>2.2){c.st='eat';c.et=RP.calm?R(4,8):R(.9,1.6);RP.glowF[c.f]=Math.min(6,RP.glowF[c.f]+.35);if(Math.random()<.5)air(p,2)}}
 else if(c.st==='eat'){c.et-=dt;/* grazing: a slow arc round the feeder, nose a little down */
  const q=Math.atan2(p[2],p[0]-feedW(c.f))+.55,r=S*.85;t=[feedW(c.f)+Math.cos(q)*r,c.T[1]-.03,Math.sin(q)*r];U*=.26;if(c.et<=0)c.st='out'}
 else{if(!c.exit)c.exit=p[0]<0?-1:1;t=[c.exit*(halfAt(c.z0)+1.2),c.y0+.08,c.z0];U*=1.15}
 let x=t[0]-p[0],y=t[1]-p[1],z=t[2]-p[2],l=Math.hypot(x,y,z)+1e-4;x/=l;y/=l;z/=l;
 const wn=c.pel||c.swirl>0?0:Math.min(1,M.wander)*(c.st==='eat'?.2:1);y+=.30*wn*Math.sin(c.wa);z+=.75*wn*Math.cos(c.wa*.73+c.an);x+=.25*wn*Math.cos(c.wa*1.1);
 const s=SC[c.sp+'|'+c.cohort];if(s&&s.n>1&&c.st==='in'&&!c.pel&&!(c.swirl>0)){const w=M.cohesion*.9;x+=(s.x/s.n-p[0])*w+s.a/s.n*w*.6;y+=(s.y/s.n-p[1])*w;z+=(s.z/s.n-p[2])*w+s.b/s.n*w*.6}
 x+=c.px||0;y+=c.py||0;z+=c.pz||0;
 if(p[1]<FLOOR+.16&&!c.pel)y+=1.6*(FLOOR+.16-p[1])/.16;if(p[1]>.88)y-=(p[1]-.88)*6;if(p[2]>1.05)z-=(p[2]-1.05)*5;if(p[2]<-.5&&p[1]<-.22)y+=(-.22-p[1])*4;
 if(PTR.on&&!CAM.held&&!c.pel){const dx=c.x-PTR.x,dy=c.y-PTR.y,d=Math.hypot(dx,dy);if(d<100){const q=(1-d/100)*1.5;x+=C.r[0]*dx/(d+1)*q;z+=C.r[2]*dx/(d+1)*q;y-=dy/(d+1)*q;U*=1+.5*q}}
 const yt=Math.atan2(z,x),pt=clamp(Math.atan2(y,Math.hypot(x,z)),-.75,.75),mx=(c.swirl>0?4.5:c.st==='eat'?1.5:3.0)*(.55+.45*calm)*Math.max(.8,M.pace);
 let da=wrap(yt-c.yaw);const want=clamp(da*3.6,-mx,mx);c.w+=(want-c.w)*Math.min(1,dt*5.5);c.yaw=wrap(c.yaw+c.w*dt);c.wp+=(clamp((pt-c.pit)*3.2,-1.8,1.8)-c.wp)*Math.min(1,dt*5);c.pit+=c.wp*dt;
 /* steady callers beat all the time; bursty ones kick and glide */
 c.th+=dt*(1.7+M.burst*1.2);const b=k===1||k===3?0:M.burst*.85,kick=lerp(1,Math.pow(Math.max(0,Math.sin(c.th)),2)*2,b);U*=near*lerp(1,.55+.65*kick,b);U*=1-.35*Math.min(1,Math.abs(da)/1.6);c.u+=(U-c.u)*Math.min(1,dt*(U>c.u?4:1.3));
 const cp=Math.cos(c.pit),v=c.u*dt;p[0]+=Math.cos(c.yaw)*cp*v;p[1]+=Math.sin(c.pit)*v;p[2]+=Math.sin(c.yaw)*cp*v;
 c.amp=k===1?0:clamp(.42+.75*kick*Math.min(1,c.u/.35)+.35*Math.min(1,Math.abs(c.w)/2),0,1.7);c.tail+=dt*6.283*clamp(.3*c.u/(.17*len(c)),.7,4.2);if(c.tail>6.283)c.tail-=6.283}
/* a crowd is drawn a little smaller, so that the water still shows */
let crowd=1;const len=c=>(RP.calm?.30:.21)*crowd*c.sz*(PHONE?.92:1);
function apart(){const n=CR.length;for(const c of CR)c.px=c.py=c.pz=0;if(n>260)return;for(let i=0;i<n;i++){const a=CR[i];if(!a.p)continue;for(let j=i+1;j<n;j++){const b=CR[j];if(!b.p)continue;const x=a.p[0]-b.p[0],y=a.p[1]-b.p[1],z=a.p[2]-b.p[2],d=x*x+y*y+z*z,r=(len(a)+len(b))*.42;if(d<r*r&&d>1e-7){const q=(1-Math.sqrt(d)/r)*1.3/Math.sqrt(d);a.px+=x*q;a.py+=y*q;a.pz+=z*q;b.px-=x*q;b.py-=y*q;b.pz-=z*q}}}}

const air=(p,n)=>{for(let i=0;i<n&&AIR.length<240;i++)AIR.push({p:[p[0]+R(-.02,.02),p[1],p[2]+R(-.02,.02)],r:R(.006,.016),v:R(.10,.22),ph:R(0,6.283),l:1})};
const flatUpdate=update,flatPaint=paint,flatDrop=drop,flatSpec=specFrame,flatCard=card,flatTags=tags;
function update3(dt){const T=performance.now()/1000;camera(dt,T);tick(dt);crowd+=((CR.length>60?Math.max(.62,Math.pow(60/CR.length,.28)):1)-crowd)*Math.min(1,dt*.8);const SC={};for(const c of CR){if(!c.p)settle(c);if(c.st==='in'&&!c.pel){const k=c.sp+'|'+c.cohort,s=SC[k]||(SC[k]={x:0,y:0,z:0,a:0,b:0,n:0});s.x+=c.p[0];s.y+=c.p[1];s.z+=c.p[2];s.a+=Math.cos(c.yaw);s.b+=Math.sin(c.yaw);s.n++}}
 apart();for(const c of CR){swim(c,dt,T,SC);const q=project(...c.p);c.x=q[0];c.y=q[1];c.d=q[2];if(c.pel){const f=c.pel,m=[c.p[0]+Math.cos(c.yaw)*len(c)*.45,c.p[1],c.p[2]+Math.sin(c.yaw)*len(c)*.45];if(Math.hypot(f.p[0]-m[0],f.p[1]-m[1],f.p[2]-m[2])<.055){f.gone=1;c.pel=null;eaten(c,f)}}}
 CR=CR.filter(c=>{const k=!(c.st==='out'&&Math.abs(c.p[0])>halfAt(c.p[2])+.5);if(!k)c.gone=1;return k});
 for(const f of FOOD){if(f.gone)continue;if(f.p[1]>FLOOR+.02){f.p[1]-=f.v*dt;f.p[0]+=Math.sin(f.ph+f.p[1]*9)*.018*dt*6;f.p[2]+=Math.cos(f.ph+f.p[1]*7)*.018*dt*6}else{f.land+=dt;if(f.land>12)f.gone=1}
  if(!f.taker||f.taker.gone||f.taker.pel!==f){let b=null,bd=1.1;for(const c of CR){if(c.pel||c.st==='out'||c.swirl>0||!c.p)continue;const d=(c.p[0]-f.p[0])**2+(c.p[1]-f.p[1])**2+(c.p[2]-f.p[2])**2;if(d<bd){bd=d;b=c}}if(b){b.pel=f;f.taker=b}}}
 FOOD=FOOD.filter(f=>!f.gone);AIR.forEach(b=>{b.p[1]+=b.v*dt;b.p[0]+=Math.sin(b.ph+b.p[1]*22)*.02*dt*3;b.l-=dt*.28});AIR=AIR.filter(b=>b.l>0&&b.p[1]<1.36);
 SPK.forEach(s=>{for(let i=0;i<3;i++){s.p[i]+=s.v[i]*dt;s.v[i]*=1-1.6*dt}s.l-=dt*1.2});SPK=SPK.filter(s=>s.l>0);RNG.forEach(r=>r.l-=dt*1.1);RNG=RNG.filter(r=>r.l>0)}
function eaten(c,f){FED++;air(f.p,5);RNG.push({p:[...f.p],l:.7});for(let j=0;j<8&&SPK.length<300;j++){const a=j/8*6.283;SPK.push({p:[...f.p],v:[Math.cos(a)*.22,R(-.1,.15),Math.sin(a)*.22],l:.8,c:SPS.indexOf(c.sp)})}chime(c.sp,true);try{if(navigator.vibrate&&navigator.userActivation&&navigator.userActivation.hasBeenActive)navigator.vibrate(7)}catch(e){}}
function drop3(x,y){const n=3+Math.floor(Math.random()*3),q=under(x,y,-.1);RNG.push({p:q,l:1});for(let i=0;i<n;i++)FOOD.push({p:[q[0]+R(-.05,.05),Math.max(q[1]+R(-.03,.03),FLOOR+.05),q[2]+R(-.12,.12)],v:R(.06,.11),ph:R(0,6.283),land:0});tone(880,.035,.25,'sine')}

/* ---------- what the page tells the water, every frame ---------- */
let QUAL=1;
const dimOf=c=>((FOCUS&&c.sp!==FOCUS)||(SEL&&c.sp!==SEL)?.13:1)*cityDim(c.sp)*(globalThis.ecReady?ecFoodDim(c.sp):1);
/* people are counted by the week; a day after the last count shows the last one */
function people(){const w=week()||GE.people.filter(w=>w.to<RP.day).at(-1);return w?Math.round(w.visits/7):0}
function frame(T){const [top,bot,light]=water(),diet=globalThis.ecReady?ecDiet():{missing:false},v=globalThis.ecReady?ecSelected():[0,0,0,0,0,0],mx=Math.max(1,...v),S=feedSize(),day=DAYS.indexOf(RP.day),hour=Math.min(23.99,RP.m/60),n=CR.length;bp=0;
 three(C.a,0,8);two(QUAL,0,2);two(light,0,2);two(hour,0,24);two(RP.storm||0,0,1);three(CAM.yaw%6.2831853>4?CAM.yaw-6.2831853:CAM.yaw<-4?CAM.yaw+6.2831853:CAM.yaw,-4,4);three(CAM.pitch,-2,2);three(CAM.dist,.5,8);rgb(top).forEach(x=>two(x,0,1));rgb(bot).forEach(x=>two(x,0,1));
 two(S,0,1);two(Math.max(1.2,C.a*1.5),0,8);two(day<0?93:day,0,93);const sh=RP.feedN[0]?RP.pay/RP.feedN[0]:0;two(RP.pay>0?Math.max(.12,sh):0,0,1);
 for(let f=0;f<6;f++)two(f===0&&diet.missing?0:v[f]?.18+.82*Math.log1p(v[f])/Math.log1p(mx):0,0,1);one((typeof EC==='object'&&EC.food!==null?EC.food:-1)+1);one(diet.missing?1:0);for(let f=0;f<6;f++)two(RP.glowF[f],0,6);for(const sp of SPS)two(RP.beat?RP.beat[sp]||0:0,0,1);two(people(),0,4095);
 const b=specBox();one(b?1:0);if(b){b.r.forEach(x=>two(x,-1,2));one(SPS.indexOf(SEL));three(wrap(SPIN.yaw),-4,4);two(SPIN.pitch,-2,2);one({gut:1,spine:2,fin:3,heart:4,tail:5}[LENS]||0)}
 const L=PHONE?700:1100,m=Math.min(n,L),nl=FOOD.length*2+AIR.length+SPK.length+RNG.length;two(m,0,4095);two(nl,0,4095);
 for(let i=0;i<m;i++){const c=CR[i],p=c.p,k=KIND[c.sp],e=smooth(halfAt(p[2])+.48,halfAt(p[2])+.12,Math.abs(p[0]));three(p[0],-6,6);three(p[1],-3,3);three(p[2],-6,6);
  /* the cut-out never keeps its good side to you */
  two(k===1?wrap(c.yaw+.9*Math.sin(T*.8+c.an)):c.yaw,-7,7);two(c.pit,-2,2);two(k===1?.16*Math.sin(T*1.7+c.an):clamp(-c.w*.22,-.6,.6),-2,2);one(SPS.indexOf(c.sp));two(len(c),0,1);two(c.tail,0,6.2831853);two(dimOf(c)*e,0,1);two(c.amp||0,0,3);two(clamp(-c.w*.5,-1.15,1.15),-6,6)}
 const put=(p,s,col,a,k)=>{three(p[0],-6,6);three(p[1],-3,3);three(p[2],-6,6);two(s,0,1);one(col);two(a,0,1);one(k)};
 for(const f of FOOD){const a=Math.min(1,(12-f.land)/3);put(f.p,.055,18,.8*a,0);put(f.p,.034,18,a,2)}for(const a of AIR)put(a.p,a.r,17,Math.min(1,a.l*1.4),1);for(const s of SPK)put(s.p,.020+.012*s.l,s.c,s.l,0);for(const r of RNG)put(r.p,(1-r.l)*.20+.015,17,r.l*.7,4);
 return take()}

/* ---------- over the water: names, the gate, the way to the food ---------- */
function over(T){const g=tc;g.setTransform(DPR,0,0,DPR,0,0);g.globalCompositeOperation='source-over';g.globalAlpha=1;g.clearRect(0,0,TW,TH);const S=feedSize(),font='system-ui,-apple-system,"Noto Sans Thai","Noto Sans Myanmar",sans-serif';
 if(FOCUS||(globalThis.ecReady&&EC.food!==null)){let n=0;g.lineWidth=1;for(const c of CR){if(c.st!=='in'||c.pel||c.swirl>0||FOCUS&&c.sp!==FOCUS||EC.food!==null&&c.f!==EC.food||n++>26)continue;const a=c.p,t=c.T,m=[lerp(a[0],t[0],.6),lerp(a[1],t[1],.15),lerp(a[2],t[2],.6)],at=k=>project(...[0,1,2].map(i=>(1-k)*(1-k)*a[i]+2*k*(1-k)*m[i]+k*k*t[i]));
  g.strokeStyle=c.deny?'#ee8989':FOODCOL[c.f];g.globalAlpha=.34*cityDim(c.sp);g.setLineDash([2,5]);g.beginPath();for(let i=0;i<=12;i++){const q=at(i/12);i?g.lineTo(q[0],q[1]):g.moveTo(q[0],q[1])}g.stroke();g.setLineDash([]);const q=at((T*.55+c.ph)%1);g.globalAlpha=.95*cityDim(c.sp);foodShape(g,c.f,q[0],q[1],3.4,0)}}
 g.textAlign='center';g.textBaseline='middle';
 if(RP.pay>0){const q=project(feedW(0),FLOOR+1.55*S,0);g.globalAlpha=1;g.font='700 13px ui-monospace,Menlo,monospace';g.lineWidth=3;g.strokeStyle='rgba(20,2,6,.8)';g.strokeText('402',q[0],q[1]);g.fillStyle='#ff9d98';g.fillText('402',q[0],q[1])}
 const turned=smooth(.22,.42,Math.abs(wrap(CAM.yaw)));if(turned>.01){g.font=`600 12px ${font}`;for(let f=0;f<6;f++){const q=project(feedW(f),FLOOR+1.95*S,0);if(q[2]<.4||q[0]<0||q[0]>TW)continue;g.globalAlpha=turned*.95;g.lineWidth=3;g.strokeStyle='rgba(2,14,20,.8)';const t=s('f_'+FEED[f]);g.strokeText(t,q[0],q[1]);g.fillStyle=FOODCOL[f];g.fillText(t,q[0],q[1])}}
 g.globalAlpha=1;g.textAlign='left';flatTags(g,T)}
let sent=0;function paint3(time){beats();if(!C.e)camera(0,time);const g=ground();if(g!==null){VM.floor.value=SEA.floor=g}if(CR.some(c=>!c.p))CR.forEach(c=>{if(!c.p)settle(c)});VM.frame.value=SEA.frame=frame(time);sent++;over(time);pace(time)}

/* ---------- the specimen turns in the same water, behind a window in the card ---------- */
const SPIN={yaw:0,pitch:.06,held:false,at:-99,oy:0,op:0,v:0};const VIEW={gut:[.12,.04],spine:[.30,.42],fin:[.05,.10],heart:[.62,.05],tail:[-.75,.10]};
function specBox(){const el=$('card');if(el.hidden||!SEL||SEA.bare)return null;const cv=el.querySelector('canvas.spec');if(!cv)return null;const r=cv.getBoundingClientRect(),t=$('tankBox').getBoundingClientRect(),k=el.getBoundingClientRect();if(!r.width||r.top<k.top-4||r.bottom>k.bottom+4)return null;return {cv,r:[(r.left-t.left)/t.width,(r.top-t.top)/t.height,r.width/t.width,r.height/t.height],w:r.width,h:r.height}}
function spec3(T){const el=$('card');if(el.hidden||!SEL)return;const cv=el.querySelector('canvas.spec');if(!cv)return;if(cv.width!==1){cv.width=cv.height=1}
 el.style.setProperty('--ht',cv.offsetTop+'px');el.style.setProperty('--hh',cv.offsetHeight+'px');el.style.setProperty('--hl',cv.offsetLeft+'px');
 const now=performance.now()/1000,dt=Math.min(.05,now-(spec3.t||now));spec3.t=now;if(!SPIN.held){SPIN.oy+=SPIN.v*dt;SPIN.v*=Math.exp(-dt*2);if(now-SPIN.at>5){SPIN.oy=wrap(SPIN.oy);const k=1-Math.exp(-dt*1.2);SPIN.oy-=SPIN.oy*k;SPIN.op-=SPIN.op*k}}
 const v=VIEW[LENS],ty=v?v[0]+.10*Math.sin(now*.6):.95*Math.sin(now*.38),tp=v?v[1]:.07+.06*Math.sin(now*.27),k=1-Math.exp(-dt*3);SPIN.by=(SPIN.by??ty)+(ty-(SPIN.by??ty))*k;SPIN.bp=(SPIN.bp??tp)+(tp-(SPIN.bp??tp))*k;SPIN.yaw=SPIN.by+SPIN.oy;SPIN.pitch=clamp(SPIN.bp+SPIN.op,-.9,.9)}
/* where a place on the body lands in the window; same camera as rive/sea.as */
function specAt(sp,x,y,w,h){const M=morph(sp),a=w/h,tan=.24,far=Math.max((.50+.09*Math.cos(SPIN.yaw))/(tan*a),(1.60*M.h+.03+.40*Math.abs(Math.sin(SPIN.pitch)))/tan),cp=Math.cos(SPIN.pitch),sp_=Math.sin(SPIN.pitch),cy=Math.cos(SPIN.yaw),sy=Math.sin(SPIN.yaw),X=[cy*cp,sp_,sy*cp],Y=[-cy*sp_,cp,-sy*sp_],q=[0,1,2].map(i=>X[i]*x+Y[i]*y);q[1]-=M.h*.30;
 const e=[0,.10*far,far+.10*Math.abs(sy)],d=Math.hypot(...e),f=e.map(v=>-v/d),u=[0,-f[2],f[1]],r=q.map((v,i)=>v-e[i]),z=r[0]*f[0]+r[1]*f[1]+r[2]*f[2];return [(1+r[0]/(z*tan*a))*w/2,(1-(r[1]*u[1]+r[2]*u[2])/(z*tan))*h/2]}
function organ3(sp,px,py,w,h){const M=morph(sp),P=[];const U=u=>P0+(P1-P0)*u;for(let i=0;i<=8;i++){const u=.14+.5*i/8;P.push(['gut',U(u),-.16*M.h,1]);const v=.06+.74*i/8;P.push(['spine',U(v),.56*M.f(v),1]);const t=.3+.48*i/8;P.push(['fin',U(t),M.f(t)+M.h*.38,1])}
 P.push(['heart',M.heart[0],-M.heart[1],.6],['tail',-.40,0,.8],['tail',-.47,M.h*.7,.8],['tail',-.47,-M.h*.7,.8]);let b=null,bd=46;for(const [k,x,y,m] of P){const q=specAt(sp,x,y,w,h),d=Math.hypot(q[0]-px,q[1]-py)*m;if(d<bd){bd=d;b=k}}return b}
function card3(){flatCard();const cv=$('card').querySelector('canvas.spec');if(!cv)return;let d=null;cv.onclick=null;cv.style.touchAction='pan-y';cv.style.cursor='grab';
 cv.onpointerdown=e=>{d={x:e.clientX,y:e.clientY,oy:SPIN.oy,op:SPIN.op,m:false,t:e.timeStamp,lx:e.clientX};try{cv.setPointerCapture(e.pointerId)}catch(_){}};
 cv.onpointermove=e=>{if(!d)return;const dx=e.clientX-d.x,dy=e.clientY-d.y;if(Math.hypot(dx,dy)>6)d.m=true;if(d.m){SPIN.held=true;SPIN.oy=d.oy-dx*.013;SPIN.op=clamp(d.op+dy*.008,-.8,.8);const q=Math.max(1,e.timeStamp-d.t);SPIN.v=clamp(-(e.clientX-d.lx)*.013/q*1000,-5,5);d.t=e.timeStamp;d.lx=e.clientX;SPIN.at=performance.now()/1000}};
 const end=e=>{if(d&&!d.m&&e.type==='pointerup'){const r=cv.getBoundingClientRect(),o=organ3(SEL,e.clientX-r.left,e.clientY-r.top,r.width,r.height);if(o)lens(LENS===o?null:o)}d=null;SPIN.held=false};cv.onpointerup=end;cv.onpointercancel=end;spec3(0)}

/* ---------- turning the sea: drag across; a tap still feeds ---------- */
function hands(){const box=$('tankBox');let d=null;
 box.addEventListener('pointerdown',e=>{if(e.target!==tank)return;d={id:e.pointerId,x:e.clientX,y:e.clientY,oy:CAM.oy,op:CAM.op,m:false,t:e.timeStamp,lx:e.clientX,mouse:e.pointerType==='mouse'}},true);
 box.addEventListener('pointermove',e=>{if(!d||e.pointerId!==d.id)return;const dx=e.clientX-d.x,dy=e.clientY-d.y;if(!d.m&&Math.hypot(dx,dy)>8){d.m=true;try{tank.setPointerCapture(e.pointerId)}catch(_){}box.classList.add('turning')}
  if(d.m){e.stopPropagation();CAM.held=true;PTR.on=false;CAM.oy=d.oy-dx/TW*2.6;if(d.mouse)CAM.op=d.op+dy/TH*1.0;const q=Math.max(1,e.timeStamp-d.t);CAM.vy=clamp(-(e.clientX-d.lx)/TW*2.6/q*1000,-3,3);d.t=e.timeStamp;d.lx=e.clientX;CAM.at=performance.now()/1000;wake()}},true);
 const end=e=>{if(!d||e.pointerId!==d.id)return;if(d.m){if(e.type==='pointerup')e.stopPropagation();CAM.held=false;CAM.at=performance.now()/1000;box.classList.remove('turning')}d=null};box.addEventListener('pointerup',end,true);box.addEventListener('pointercancel',end,true);
 /* Shift and an arrow turn it from the keyboard */
 tank.addEventListener('keydown',e=>{if(!e.shiftKey||(e.key!=='ArrowLeft'&&e.key!=='ArrowRight'))return;e.preventDefault();e.stopImmediatePropagation();CAM.vy+=e.key==='ArrowLeft'?-.9:.9;CAM.at=performance.now()/1000},true)}

/* ---------- speed: fewer pixels when frames run late ---------- */
let pT=0,pN=0,pTry=null,pRest=0;function pace(t){if(!pT||t-pT>3){pT=t;pN=0;return}pN++;if(t-pT<1.4)return;const ms=(t-pT)/pN*1000;pT=t;pN=0;if(!SEA.ready||document.hidden)return;SEA.ms=ms;
 /* fewer pixels only helps when the pixels are what is slow: two steps without a gain and the picture goes back */
 if(pTry){const won=ms<pTry.ms*.88;if(won)pTry=null;else if(++pTry.n>=2){QUAL=pTry.q;pTry=null;pRest=t+30;return}}
 if(ms>25&&t>pRest&&QUAL>.42*BUDGET()){pTry??={ms,q:QUAL,n:0};QUAL=Math.max(.42*BUDGET(),QUAL*.82)}}
const BUDGET=()=>{const d=Math.min(devicePixelRatio||1,2),px=TW*TH*d*d;return Math.min(1,Math.sqrt((PHONE?.75e6:1.9e6)/Math.max(px,1)))};

/* ---------- start and stop ---------- */
const VM={};let rive=null,cvs=null;const SEA=globalThis.SEA={ready:false,on:false,C,CAM,SPIN,project,under,specAt,feedW,settle,ms:0,stat,get q(){return QUAL},shot:null};
function start(){if(SEA.on)return;SEA.on=true;document.body.classList.add('sea');update=update3;paint=paint3;drop=drop3;specFrame=spec3;card=card3;camera(0,performance.now()/1000);CR.forEach(c=>{if(!c.p)settle(c)});SPARKS=[];RIP=[];PEL=[];BUB=[];groundOf=undefined;VM.stat.value=SEA.stat_=stat();QUAL=BUDGET();hands();card();paint(performance.now()/1000);
 if($('seaKey'))$('seaKey').hidden=false;setTimeout(()=>{if(SEA.on&&!SEL)say(s('sea_drag'))},9000)}
function stop(){if(!SEA.on)return;SEA.on=false;document.body.classList.remove('sea');update=flatUpdate;paint=flatPaint;drop=flatDrop;specFrame=flatSpec;card=flatCard;spawn=flatSpawn;try{rive&&rive.cleanup()}catch(e){}cvs&&cvs.remove();if($('seaKey'))$('seaKey').hidden=true;seek(RP.m);card()}
/* one picture of the water and what is written on it, for the share card */
SEA.shot=()=>new Promise(done=>{const c=document.createElement('canvas');c.width=tank.width;c.height=tank.height;const g=c.getContext('2d');let n=0;SEA.bare=1;const go=()=>{if(n<3){n++;requestAnimationFrame(go);return}g.clearRect(0,0,c.width,c.height);g.drawImage(cvs,0,0,c.width,c.height);const a=g.getImageData(c.width>>1,c.height>>1,1,1).data[3];if(a||n++>12){g.drawImage(tank,0,0);SEA.bare=0;done(c)}else setTimeout(()=>requestAnimationFrame(go),0)};requestAnimationFrame(go)});
function fitCanvas(){if(!rive)return;rive.layout=new SEA.R.Layout({fit:SEA.R.Fit.Layout,alignment:SEA.R.Alignment.Center,layoutScaleFactor:Math.min(devicePixelRatio||1,2)});rive.resizeDrawingSurfaceToCanvas(Math.min(devicePixelRatio||1,2));QUAL=Math.min(QUAL,BUDGET())}
function load(){const t=document.createElement('canvas');if(!t.getContext('webgl2'))return;const el=document.createElement('script');el.src=BASE+'rive.js';el.onload=()=>{const Rv=SEA.R=globalThis.rive;if(!Rv)return;Rv.RuntimeLoader.setWasmUrl(BASE+'rive.wasm');if(Rv.RuntimeLoader.setWasmFallbackUrl)Rv.RuntimeLoader.setWasmFallbackUrl(BASE+'rive_fallback.wasm');
  cvs=document.createElement('canvas');cvs.className='seawater';cvs.setAttribute('aria-hidden','true');tank.before(cvs);
  rive=SEA.rive=new Rv.Rive({src:BASE+'sea.riv',canvas:cvs,artboard:'Sea',stateMachine:'Sea Machine',autoplay:true,autoBind:true,enableGPUCanvas:true,
   onLoad:()=>{const v=rive.viewModelInstance;if(!v){cvs.remove();return}VM.stat=v.string('stat');VM.floor=v.string('floor');VM.frame=v.string('frame');const r=v.number('ready');r.on(()=>{if(r.value>0&&!SEA.ready){SEA.ready=true;CAM.from=performance.now()/1000}});fitCanvas();start()},
   onLoadError:()=>{cvs.remove();cvs=null}})};document.head.append(el);
 new ResizeObserver(()=>setTimeout(fitCanvas,80)).observe($('tankBox'))}
SEA.VM=VM;SEA.start=start;SEA.stop=stop;
Object.assign(S.en,{sea_drag:'Drag across the water to turn it.',sea_key:'Drag to turn the sea. The ground is 93 days wide and 24 hours deep, now at the gold lines: the higher it stands, the more was asked. Follow a caller and it becomes that caller’s ground. Gold lanterns at the surface: people, an average day that week or in the last week counted.'});
Object.assign(S.th,{sea_drag:'ลากบนผิวน้ำเพื่อหมุนทะเล',sea_key:'ลากเพื่อหมุนทะเล พื้นทะเลกว้าง 93 วัน ลึก 24 ชั่วโมง เส้นสีทองคือตอนนี้ ยิ่งสูง คำขอยิ่งมาก เลือกตามตัวใด พื้นจะกลายเป็นของตัวนั้น โคมสีทองบนผิวน้ำคือคน เฉลี่ยต่อวันในสัปดาห์นั้น หรือสัปดาห์ล่าสุดที่นับได้'});
Object.assign(S.my,{sea_drag:'ပင်လယ်ကို လှည့်ရန် ရေပေါ်တွင် ဆွဲပါ။',sea_key:'ပင်လယ်ကို လှည့်ရန် ဆွဲပါ။ ပင်လယ်ကြမ်းပြင်သည် ရက် 93 ကျယ်ပြီး 24 နာရီ နက်သည်၊ ရွှေရောင်မျဉ်းများက ယခုကို ပြသည်။ မြင့်လေ တောင်းဆိုမှု များလေ။ တစ်ဦးကို လိုက်ကြည့်လျှင် ထိုသူ၏ ကြမ်းပြင် ဖြစ်လာသည်။ ရေပေါ်ရှိ ရွှေရောင်မီးအိမ်များသည် လူများ၊ ထိုသီတင်းပတ် သို့မဟုတ် နောက်ဆုံးရေတွက်ခဲ့သည့် သီတင်းပတ်၏ တစ်ရက်ပျမ်းမျှ။'});
{const t=texts;texts=function(){t();if($('seaKey'))$('seaKey').textContent=s('sea_key')};if($('seaKey'))$('seaKey').textContent=s('sea_key')}
if(Q.has('dry')){CAM.from=1e-9;VM.stat={};VM.floor={};VM.frame={};cvs=document.createElement('canvas');start();return}
if(document.readyState==='complete')load();else addEventListener('load',()=>setTimeout(load,60));
})();

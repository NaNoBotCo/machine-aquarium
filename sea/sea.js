/* The tank in three dimensions. The page's own clock and counts are unchanged (tick, seek, spawn in index.html);
   here the cast gets a depth, bodies that turn, ground to walk on, and a camera. Rive draws them: rive/sea.as, published to sea/sea.riv.
   Without WebGL2, with reduced motion, or if the file does not arrive, the flat tank stays. */
'use strict';
(()=>{
const BASE=new URL('.',document.currentScript.src).href,Q=new URLSearchParams(location.search);
if(RM||Q.has('flat')||(navigator.connection&&navigator.connection.saveData))return;
const FLOOR=-.70,HALF=.32492,D0=1/HALF,PHONE=matchMedia('(pointer:coarse)').matches&&Math.min(screen.width,screen.height)<800;
const clamp=(v,a,b)=>v<a?a:v>b?b:v,lerp=(a,b,k)=>a+(b-a)*k,smooth=(a,b,v)=>{const k=clamp((v-a)/(b-a),0,1);return k*k*(3-2*k)},wrap=a=>{while(a>Math.PI)a-=2*Math.PI;while(a<-Math.PI)a+=2*Math.PI;return a},R=(a,b)=>a+Math.random()*(b-a);

/* ---------- numbers as text: six bits a character ---------- */
const BUF=new Uint8Array(160000);let bp=0;const TD=new TextDecoder();
const one=v=>{BUF[bp++]=48+(v&63)},two=(v,a,b)=>{const q=Math.round(clamp((v-a)/(b-a),0,1)*4095)||0;BUF[bp++]=48+(q>>6);BUF[bp++]=48+(q&63)},
 three=(v,a,b)=>{const q=Math.round(clamp((v-a)/(b-a),0,1)*262143)||0;BUF[bp++]=48+(q>>12);BUF[bp++]=48+(q>>6&63);BUF[bp++]=48+(q&63)},take=()=>TD.decode(BUF.subarray(0,bp));
const rgb=c=>c[0]==='#'?hx(c).map(v=>v/255):c.match(/\d+/g).map(v=>v/255);

/* ---------- bodies, once ---------- */
const MARKS=['stripe','spots','bar','chevron','saddle','twobars','ocellus','belly','mask','dash','collar','grid','membrane','none'];
/* shapes for the fish of the cast (KIND is the page's) */
const SHAPE={ExaSearchBot:{h:.215,hp:.052,k:1.25,mark:14,t:.125},SemrushBot:{h:.112,hp:.040,k:.62,mark:15,t:.105},rest:{h:.082,hp:.022,k:.80,mark:16,t:.095}};
const STAND={10:.135,11:.168,12:.232,13:.172,14:.163,15:.163},BULK={10:1.02,11:.98,12:.98,13:1.02,14:1,15:1.06,16:1.22,17:1.22,18:1.18,19:1.55};
const sideways=k=>k===11||k===12||k===14;
/* size: all it asked for in 93 days. feelers and whiskers: how often it reads robots.txt. claws: what it did when search was refused */
const TOP=Math.max(...SPS.map(sp=>VK.guide[sp].n)),SCL=Object.fromEntries(SPS.map(sp=>[sp,(KIND[sp]===4?1:.56+.70*Math.pow(VK.guide[sp].n/TOP,.35))*(BULK[KIND[sp]]||1)]));
const RULES=VK.foods.indexOf('robots'),FEEL=Object.fromEntries(SPS.map(sp=>[sp,clamp(Math.log10(1+VK.guide[sp].diet[RULES]/VK.guide[sp].n*8000)/Math.log10(113),0,1)]));
const CLAW=sp=>{const g=ANA[sp]&&ANA[sp].gate;return g?g.kind==='more'?1:g.kind==='stop'?2:0:0};
const tall=sp=>SHAPE[sp]?SHAPE[sp].h:morph(sp).h;
function stat(){bp=0;one(PHONE?1:4);for(const sp of SPS){const M=morph(sp),g=VK.guide[sp],gs=M.gut.reduce((a,b)=>a+b,0)||1,hm=Math.max(...g.hours,1),dm=Math.max(...g.daily,1);
 rgb(col(sp)).forEach(v=>two(v,0,1));one(KIND[sp]||0);const Z=SHAPE[sp]||{h:M.h,hp:M.hp,k:SNOUT[fam(sp)]};two(Z.h,0,.5);two(Z.hp,0,.5);two(Z.k,0,2);two(M.ue,0,1);two(M.fork||0,0,1);one(Z.mark??MARKS.indexOf(MARK[sp]));two(Z.t??Math.max(M.h*1.15,.085),0,.5);two(M.pace,0,2);
 const q=Z.h/M.h;two(M.heart[0],-.5,.5);two(-M.heart[1]*q,-.5,.5);two(M.heart[2]*Math.min(q,1.2),-.5,.5);const e=M.eye||[0,0,0];two(e[0]-(Z.mark===14?.005:0),-.5,.5);two(Z.mark===14?.02:-e[1]*q,-.5,.5);two(Z.mark===15?.020:e[2],-.5,.5);two(FEEL[sp],0,1);one(CLAW(sp));
 M.gut.forEach(v=>two(v/gs,0,1));g.hours.forEach(v=>two(v/hm,0,1));g.daily.forEach(v=>two(Math.sqrt(v/dm),0,1))}return take()}

/* ---------- the ground: the north of Thailand, with every place whose page was opened standing on it; or 93 days across and 24 hours deep.
   Either is for everyone or for the caller in focus. PLC is the page's: sea/places.json, read ---------- */
const PLACES=()=>globalThis.PLC&&PLC.ok?PLC:null;let FLOORIS='map';const mapped=()=>FLOORIS==='map'&&!!PLACES();
const mapR=()=>clamp(C.a*.70+1.05,1.45,2.30),mapZ=()=>-.46-.27*mapR(),onMap=(u,v)=>[u*mapR(),mapZ()-v*mapR()];
let groundOf,GW=null,GN=null,GT=-9,nonce=0,MAPK=0;
const duneAt=(x,z)=>.016*Math.sin(x*5.1+z*2)+.011*Math.sin(z*9-x*2.2);
/* flat under the stands */
function landAt(x,z){const P=PLACES(),o=smooth(-.18,-.75,z);if(!P||!o)return 0;const g=P.grid,q=mapR(),a=(x/q/P.span+1)/2*(g-1),b=((mapZ()-z)/q/P.span+1)/2*(g-1);if(!(a>=0&&b>=0&&a<g-1&&b<g-1))return 0;const i=a|0,j=b|0,f=a-i,h=P.land,k=j*g+i,u=h[k]+(h[k+1]-h[k])*f,v=h[k+g]+(h[k+g+1]-h[k+g])*f;return (u+(v-u)*(b-j))*o}
/* the height under a foot, the same as the floor shader's */
function hillAt(G,x,z){if(G==='map')return landAt(x,z);const a=(x/Math.max(1.2,C.a*1.5)+1)/2,o=(-.46-z)/2.7;if(!G||!(a>0&&a<1&&o>0&&o<1))return 0;const q=a*(DAYS.length-1),i=Math.min(Math.floor(q),DAYS.length-2),r=o*23,j=Math.min(Math.floor(r),22),fx=q-i,f=r-j,fy=f*f*(3-2*f),u=G[i*24+j]*(1-fy)+G[i*24+j+1]*fy,v=G[(i+1)*24+j]*(1-fy)+G[(i+1)*24+j+1]*fy;return u+(v-u)*fx}
function gnd(x,z){const k=smooth(0,1,(performance.now()/1000-GT)/1.6),h=GW&&k<1&&GW!==GN?lerp(hillAt(GW,x,z),hillAt(GN,x,z),k):hillAt(GN,x,z);return FLOOR+h*.5+duneAt(x,z)}
function ground(){const P=PLACES(),m=mapped(),key=(m?'map':'days')+'|'+FOCUS+'|'+(m?P.key():'');if(groundOf===key)return null;groundOf=key;const n=DAYS.length*24,h=new Float64Array(n);for(const sp of FOCUS?[FOCUS]:SPS){const a=CL.sp[sp].h;for(let i=0;i<n;i++)h[i]+=a[i]||0}
 const mx=Math.max(...h,1),was=GN==='map';GW=GN;GN=m?'map':h.map(v=>Math.sqrt(v/mx));GT=performance.now()/1000;if(P&&was!==m)for(const c of CR)if(c.site&&c.p)aim(c);
 if(P&&!SEA.map_){/* the list came after the animals: send those on their way to a place page to one */for(const c of CR)if(c.f===1&&c.p&&c.st!=='out'&&!c.site&&(c.site=P.visit(c.sp,Math.min(23,Math.floor(RP.m/60))))){c.st='in';aim(c)}bp=0;two(P.grid,0,4095);two(P.span,0,4);SEA.map_=take()+P.relief;bp=0;two(P.parts,0,4095);three(P.points,0,262143);SEA.map_+=take()+P.lines;bp=0;two(P.spots.length,0,4095);SEA.map_+=take()+P.spots.map(q=>q.t).join('');VM.map.value=SEA.map_}
 if(P)VM.spots.value=SEA.spots_=P.levels();
 bp=0;one(m?1:0);one(nonce=(nonce+1)&63);(FOCUS?rgb(col(FOCUS)):m?[.45,.86,.64]:[.36,.72,.74]).forEach(v=>two(v,0,1));for(let i=0;i<n;i++)two(Math.sqrt(h[i]/mx),0,1);return take()}

/* ---------- camera ---------- */
const CAM={look:[0,0,0],over:0,near:0,from:0,lift:0,yaw:0,pitch:.08,dist:D0,vy:0,vp:0,oy:0,op:0,held:false,at:-99},C={};
function camera(dt,T){if(!CAM.held){CAM.oy+=CAM.vy*dt;CAM.op+=CAM.vp*dt;const f=Math.exp(-dt*2.2);CAM.vy*=f;CAM.vp*=f;
  if(T-CAM.at>6){CAM.oy=wrap(CAM.oy);const k=1-Math.exp(-dt*.55);CAM.oy-=CAM.oy*k;CAM.op-=CAM.op*k}}
 CAM.op=clamp(CAM.op,-.16,mapped()?.95:.28);const sway=RP.calm?.12:.17;/* it opens from far off and to one side; with a caller in focus the view lifts to show its ground */
 const k=CAM.from?smooth(0,5.5,T-CAM.from):0,P=PLACES(),m=mapped(),g=(v,a)=>{const q=1-Math.exp(-dt*a);return x=>v+(x-v)*q};MAPK+=((m?1:0)-MAPK)*Math.min(1,dt*2.2);if(MAPK>.999)MAPK=1;if(MAPK<.001)MAPK=0;
 /* Place pages chosen: the eye rises until the whole map is under it. An area or a place chosen: it goes there */
 const at=m&&P.at(),over=m&&(at||P.READ.k!==null||globalThis.ecReady&&EC.food===1)?1:0;CAM.over=g(CAM.over,1.5)(over);CAM.near=g(CAM.near,1.5)(at?1:0);if(at){const q=onMap(at[0],at[1]);CAM.to=[q[0],gnd(q[0],q[1])*.8,q[1]]}
 const full=[.05*mapR(),FLOOR,mapZ()-.13*mapR()],to=CAM.to||full,goal=[0,1,2].map(i=>lerp(full[i],to[i],CAM.near)*CAM.over),fit=Math.max(1.75*mapR()/(2*HALF*C.a),1.56*mapR()/(2*HALF)),close=Math.max(1.35,.62/(HALF*C.a));CAM.look=goal;
 CAM.lift+=((FOCUS?.10:0)-CAM.lift)*Math.min(1,dt*1.1);CAM.dist=lerp(lerp(4.6,D0,k),lerp(fit,close,CAM.near),CAM.over);CAM.yaw=CAM.oy+sway*(1-.75*CAM.over)*Math.sin(T*(RP.calm?.055:.085))-1.05*(1-k)*(1-CAM.over);
 const low=Math.min(lerp(.46,1.25,MAPK),lerp(.15,.27,MAPK)+.035*Math.sin(T*.06+1)+CAM.op+CAM.lift*(1-.7*MAPK)+(.12+.42*MAPK)*(1-k));CAM.pitch=lerp(low,clamp(lerp(1.02,.74,CAM.near)+CAM.op,.3,1.35),CAM.over);
 const cp=Math.cos(CAM.pitch),o=[CAM.dist*Math.sin(CAM.yaw)*cp,CAM.dist*Math.sin(CAM.pitch),CAM.dist*Math.cos(CAM.yaw)*cp],f=o.map(v=>-v/CAM.dist),l=Math.hypot(f[0],f[2]),r=[-f[2]/l,0,f[0]/l],u=[-r[2]*f[1],r[2]*f[0]-r[0]*f[2],r[0]*f[1]],e=o.map((v,i)=>v+CAM.look[i]);
 C.e=e;C.f=f;C.r=r;C.u=u;C.a=TW/TH}
function project(x,y,z){const a=x-C.e[0],b=y-C.e[1],c=z-C.e[2],d=a*C.f[0]+b*C.f[1]+c*C.f[2];if(d<.1)return [-999,-999,d];
 return [(1+(a*C.r[0]+b*C.r[1]+c*C.r[2])/(d*HALF*C.a))*TW/2,(1-(a*C.u[0]+b*C.u[1]+c*C.u[2])/(d*HALF))*TH/2,d]}
/* the point under a place on the screen, on the sheet of water that faces the viewer */
function under(px,py,back=0){const nx=(px/TW*2-1)*HALF*C.a,ny=(1-py/TH*2)*HALF,d=[0,1,2].map(i=>C.f[i]+C.r[i]*nx+C.u[i]*ny),k=CAM.dist+back;return [0,1,2].map(i=>C.e[i]+d[i]*k)}
const halfAt=z=>C.a*(D0-Math.min(z,1.5))/D0;

/* ---------- places ---------- */
const feedSize=()=>Math.min(.255,C.a/3*.46),feedW=f=>((f+.5)/3-1)*C.a;
const flatSpawn=spawn;let FOOD=[],AIR=[],SPK=[],RNG=[];
spawn=function(sp,h,i){const n=CR.length;flatSpawn(sp,h,i);const c=CR[n],e=RP.ent[sp];if(!c)return;if(e.z===undefined)e.z=R(-1.5,.75);c.z0=clamp(e.z+R(-.28,.28)*(1.15-ETH[sp].cohesion),-1.8,.95);c.big=rday().mins[sp][i]>=300&&!RP.calm;
 /* someone after a place page goes to a place this caller opened in this hour; the rest of that feeder (lists, tags, toilets) stays at the stand */
 const P=PLACES();if(P&&c.f===1)c.site=P.visit(sp,h)};
/* the middle of what it came for, and how far round it to stand */
function aim(c){const a=TW/TH,S=feedSize(),an=c.an??R(0,6.283),K=KIND[c.sp];if(c.site&&mapped()){const q=onMap(c.site.u,c.site.v);c.fx=q[0];c.fz=q[1];c.fr=walks(K)?.075:.085;c.far=1;const y=gnd(q[0],q[1]);c.T=walks(K)?[q[0]+Math.cos(an)*c.fr,0,q[1]+Math.sin(an)*c.fr]:[q[0]+Math.cos(an)*c.fr,y+R(.09,.24)+(K===17||K===19?.12:0),q[1]+Math.sin(an)*c.fr]}
 else{c.far=0;c.fx=feedW(c.f);c.fz=0;c.fr=S;const rr=(walks(K)?R(.80,1.45):R(.62,1.15))*S;c.T=walks(K)?[c.fx+Math.cos(an)*rr,0,Math.sin(an)*rr*.9]:[c.fx+Math.cos(an)*rr,FLOOR+(K===16?1.7:K===17||K===19?R(1.5,2.1):R(.55,1.55))*S,Math.sin(an)*rr]}
 c.close=0}
/* a fish arrives from the page's clock with a place on the screen; give it one in the water */
function settle(c){const a=TW/TH,S=feedSize(),an=R(0,6.283);c.an=an;aim(c);if(c.far)c.z0=clamp(c.fz+R(-.35,.45),-2.6,.4);c.z0??=R(-1.4,.5);c.p=[(c.x/TW*2-1)*a*(D0-c.z0)/D0,clamp(1-c.y/TH*2,-.42,.82),c.z0];c.y0=clamp(1-c.lane/TH*2,-.30,.74)+R(-.06,.06);
 const d=Math.sign(c.fx-c.p[0])||1;c.yaw=d>0?R(-.3,.3):Math.PI+R(-.3,.3);c.pit=0;c.w=0;c.wp=0;c.u=.2;c.tail=c.ph;c.th=R(0,6.283);
 const K=KIND[c.sp];c.cl=0;c.go=1;c.lift=0;c.hd=c.yaw;
 if(walks(K)){if(!c.far)c.z0=clamp(c.z0*1.02+.05,-1.75,.50);c.p[2]=c.z0;c.yaw=sideways(K)?Math.PI/2+R(-.3,.3):c.hd;c.up=Math.random();c.p[1]=gnd(c.p[0],c.p[2])+.1;return}
 if(K===5){c.y0=FLOOR+R(.24,.40);c.z0=clamp(c.z0,-.5,.6)}
 if(K===16)c.y0=R(.10,.62);if(K===17)c.y0=R(-.28,.30);if(K===18)c.y0=R(-.15,.45);if(K===19){c.y0=R(-.10,.62);c.z0=clamp(c.z0-.3,-1.8,.3)}
 if(c.big){c.swirl=R(3.5,6.5);c.sr=R(.30,.62);c.sy=R(-.36,.62)}}

/* ---------- swimming: a fish moves only where it points, turns no faster than its body allows, beats its tail for its speed ---------- */
function swim(c,dt,T,SC){const M=ETH[c.sp],k=KIND[c.sp],p=c.p,S=c.fr,calm=RP.calm?.58:1;let t,near=1,U=.42*M.pace*calm*(k===16?.72:k===17?.80:k===18?.62:k===19?.62:1);c.wa+=dt*(.45+M.rare*1.8);
 if(c.pel&&(c.pel.gone||!FOOD.includes(c.pel)))c.pel=null;
 if(c.pel){t=c.pel.p;U*=1.35+.9*smooth(.5,1.6,Math.hypot(t[0]-p[0],t[2]-p[2]))}
 else if(c.st==='in'&&c.swirl>0){c.swirl-=dt;const cx=clamp(c.fx,-C.a*.55,C.a*.55),cz=c.far?clamp(c.fz,-1.6,-.35):-.35,x=p[0]-cx,z=p[2]-cz,r=Math.hypot(x,z)+1e-4,want=c.sr*(1-.25*c.sy),out=(want-r)*1.6;t=[p[0]+(-z/r+x/r*out)*.5,p[1]+(c.sy-p[1])*.5,p[2]+(x/r+z/r*out)*.5];U*=1.5}
 else if(c.st==='in'){const w=c.far?smooth(1.5,.35,Math.hypot(c.T[0]-p[0],c.T[2]-p[2])):smooth(1.25,.30,Math.abs(c.T[0]-p[0]));if(c.far)U*=1+.5*(1-w);t=[c.T[0],lerp(c.y0,c.T[1],w),lerp(c.z0,c.T[2],w)];const d=Math.hypot(c.T[0]-p[0],c.T[1]-p[1],c.T[2]-p[2]);near=clamp(d/.42,.28,1);
  if(d<.34)c.close=(c.close||0)+dt;
  if(c.deny&&!c.far&&d<S*1.25){c.st='out';c.yaw+=Math.PI*.6*(Math.random()<.5?-1:1);c.w=0;for(let j=0;j<7&&SPK.length<300;j++)SPK.push({p:[...p],v:[R(-.4,.4),R(0,.5),R(-.4,.4)],l:1,c:16})}
  else if(d<.075||c.close>2.2){c.st='eat';c.et=RP.calm?R(4,8):c.far?R(1.6,2.8):R(.9,1.6);arrive(c);if(Math.random()<.5)air(p,2)}}
 else if(c.st==='eat'){c.et-=dt;/* grazing: a slow arc round the feeder, nose a little down */
  const q=Math.atan2(p[2]-c.fz,p[0]-c.fx)+.55,r=S*.85;t=[c.fx+Math.cos(q)*r,c.T[1]-.03,c.fz+Math.sin(q)*r];U*=.26;if(c.et<=0)c.st='out'}
 else{if(!c.exit)c.exit=p[0]<0?-1:1;t=[c.exit*(halfAt(c.z0)+1.2),c.y0+.08,c.z0];U*=1.15}
 let x=t[0]-p[0],y=t[1]-p[1],z=t[2]-p[2],l=Math.hypot(x,y,z)+1e-4;x/=l;y/=l;z/=l;
 const wn=c.pel||c.swirl>0?0:Math.min(1,M.wander)*(c.st==='eat'?.2:1);y+=.30*wn*Math.sin(c.wa);z+=.75*wn*Math.cos(c.wa*.73+c.an);x+=.25*wn*Math.cos(c.wa*1.1);
 const s=SC[c.sp+'|'+c.cohort];if(s&&s.n>1&&c.st==='in'&&!c.pel&&!(c.swirl>0)){const w=M.cohesion*.9;x+=(s.x/s.n-p[0])*w+s.a/s.n*w*.6;y+=(s.y/s.n-p[1])*w;z+=(s.z/s.n-p[2])*w+s.b/s.n*w*.6}
 x+=c.px||0;y+=c.py||0;z+=c.pz||0;
 if(p[1]<FLOOR+.16&&!c.pel)y+=1.6*(FLOOR+.16-p[1])/.16;if(p[1]>.88)y-=(p[1]-.88)*6;if(p[2]>1.05)z-=(p[2]-1.05)*5;if(p[2]<-.5){const b=MAPK>.5?gnd(p[0],p[2])+.075:-.22;if(p[1]<b)y+=(b-p[1])*(MAPK>.5?9:4)}
 if(PTR.on&&!CAM.held&&!c.pel){const dx=c.x-PTR.x,dy=c.y-PTR.y,d=Math.hypot(dx,dy);if(d<100){const q=(1-d/100)*1.5;x+=C.r[0]*dx/(d+1)*q;z+=C.r[2]*dx/(d+1)*q;y-=dy/(d+1)*q;U*=1+.5*q}}
 const eats=c.st==='eat'&&!c.pel,yt=Math.atan2(z,x),lim=k===18?.16:k===19?.22:k===16?.45:.75,pt=k===17&&eats?1.05:k===5&&eats?-.55:clamp(Math.atan2(y,Math.hypot(x,z)),-lim,lim),mx=(c.swirl>0?4.5:c.st==='eat'?1.5:3.0)*(k===16?.5:k===18?.6:k===19?.42:1)*(.55+.45*calm)*Math.max(.8,M.pace);
 let da=wrap(yt-c.yaw);const want=clamp(da*3.6,-mx,mx);c.w+=(want-c.w)*Math.min(1,dt*5.5);c.yaw=wrap(c.yaw+c.w*dt);c.wp+=(clamp((pt-c.pit)*3.2,-1.8,1.8)-c.wp)*Math.min(1,dt*5);c.pit+=c.wp*dt;
 /* steady callers beat all the time; bursty ones kick and glide */
 c.th+=dt*(1.7+M.burst*1.2);const b=k>=16?0:M.burst*.85,kick=lerp(1,Math.pow(Math.max(0,Math.sin(c.th)),2)*2,b);U*=near*lerp(1,.55+.65*kick,b);if(k===17||k===18)U*=eats?.35:.45+1.5*Math.pow(Math.max(0,Math.sin(c.tail)),1.5);U*=1-.35*Math.min(1,Math.abs(da)/1.6);c.u+=(U-c.u)*Math.min(1,dt*(U>c.u?4:1.3));
 const cp=Math.cos(c.pit),v=c.u*dt;p[0]+=Math.cos(c.yaw)*cp*v;p[1]+=Math.sin(c.pit)*v;p[2]+=Math.sin(c.yaw)*cp*v;
 if(k>=16){c.go+=((eats?0:1)-c.go)*Math.min(1,dt*1.8);c.amp=c.go;c.tail+=dt*6.283*(k===16?.20+.75*c.u:k===17?.42+.3*c.go:k===18?.38:.10+.5*c.u);if(c.tail>6.283)c.tail-=6.283;if(k===17&&eats)p[1]+=(c.T[1]-p[1])*Math.min(1,dt*2);return}
 c.amp=clamp(.42+.75*kick*Math.min(1,c.u/.35)+.35*Math.min(1,Math.abs(c.w)/2),0,1.7);c.tail+=dt*6.283*clamp(.3*c.u/(.17*len(c)),.7,4.2);if(c.tail>6.283)c.tail-=6.283}
/* ---------- walking: feet on the ground, up and down its hills. Crabs go sideways and face you; lobster, hermit and decorator go nose first ---------- */
function walk(c,dt,T,SC){const M=ETH[c.sp],k=KIND[c.sp],p=c.p,S=c.fr,calm=RP.calm?.62:1,deep=c.far?-3.2:-2.2,L=len(c);let t,U=(k===13?.20:k===15?.25:k===12?.34:.30)*M.pace*calm,face=null;c.wa+=dt*(.45+M.rare*1.6);c.cl=Math.max(0,c.cl-dt*.5);
 if(c.pel&&(c.pel.gone||!FOOD.includes(c.pel)))c.pel=null;
 if(c.flee>0){/* a lobster leaves backwards, all tail */c.flee-=dt;const v=2.1*Math.max(0,c.flee)*dt;p[0]-=Math.cos(c.yaw)*v;p[2]=clamp(p[2]-Math.sin(c.yaw)*v,-2.4,.55);p[1]=gnd(p[0],p[2])+STAND[k]*L+.20*Math.sin(Math.PI*clamp(c.flee/.95,0,1));c.cl=.45+.55*Math.abs(Math.sin(c.flee*11));c.amp=.2;c.pit+=(-.25-c.pit)*Math.min(1,dt*8);return}
 if(c.pel){t=[c.pel.p[0],0,c.pel.p[2]];U*=1.7+1.2*smooth(.5,1.6,Math.hypot(t[0]-p[0],t[2]-p[2]))}
 else if(c.st==='in'){const w=c.far?1:smooth(1.15,.25,Math.abs(c.T[0]-p[0]));if(c.far)U*=1.35+1.1*smooth(.3,1.2,Math.abs(c.T[0]-p[0]));t=[c.T[0],0,lerp(c.z0,c.T[2],w)];const d=Math.hypot(c.T[0]-p[0],c.T[2]-p[2]),f=Math.hypot(c.fx-p[0],c.fz-p[2]);if(d<.45){c.close=(c.close||0)+dt;U*=clamp(d/.3,.45,1)}
  if(c.deny&&!c.far&&f<S*1.45){c.st='out';c.cl=1;if(k===10)c.flee=.95;for(let j=0;j<7&&SPK.length<300;j++)SPK.push({p:[p[0],p[1]+.05,p[2]],v:[R(-.4,.4),R(.1,.6),R(-.4,.4)],l:1,c:16})}
  else if(d<.07||c.close>3.4){c.st='eat';c.et=RP.calm?R(4.5,9):c.far?R(1.8,3):R(1.1,2);arrive(c);if(Math.random()<.25)air(p,1)}}
 else if(c.st==='eat'){c.et-=dt;/* a few steps round the edge, claws to the food */const q=Math.atan2(p[2]-c.fz,p[0]-c.fx),s=q+.5*Math.sin(c.wa*.6+c.an),r=S*(.95+.25*c.up);t=[c.fx+Math.cos(s)*r,0,c.fz+Math.sin(s)*r*.9];U*=.30;face=q+Math.PI;if(c.et<=0)c.st='out'}
 else{if(!c.exit)c.exit=p[0]<0?-1:1;t=[c.exit*(halfAt(c.z0)+1.2),0,c.z0];U*=1.12}
 let x=t[0]-p[0],z=t[2]-p[2],l=Math.hypot(x,z)+1e-4;x/=l;z/=l;const wn=c.pel||face!==null?0:Math.min(1,M.wander)*.55;z+=wn*Math.cos(c.wa*.73+c.an);
 const s=SC[c.sp+'|'+c.cohort];if(s&&s.n>1&&c.st==='in'&&!c.pel){const w=M.cohesion*.6;x+=s.a/s.n*w;z+=(s.z/s.n-p[2])*w*.6}
 x+=(c.px||0)*.8;z+=(c.pz||0)*.8;if(p[2]>.48)z-=(p[2]-.48)*8;if(p[2]<deep)z+=1;
 if(PTR.on&&!CAM.held&&!c.pel){const dx=c.x-PTR.x,dy=c.y-PTR.y,d=Math.hypot(dx,dy);if(d<70){const q=(1-d/70)*1.2;x+=C.r[0]*dx/(d+1)*q;z+=(C.r[2]*dx-dy*.8)/(d+1)*q;c.cl=Math.max(c.cl,q*.5);U*=1+.6*q}}
 c.hd=wrap(c.hd+clamp(wrap(Math.atan2(z,x)-c.hd)*4,-3.2,3.2)*dt);
 let want;if(face!==null)want=face;else if(sideways(k)){const a=wrap(c.hd+Math.PI/2),b=wrap(c.hd-Math.PI/2);want=Math.abs(wrap(a-c.yaw))<Math.abs(wrap(b-c.yaw))?a:b}else want=c.hd;
 const da=wrap(want-c.yaw);c.w+=(clamp(da*3,-2.4,2.4)-c.w)*Math.min(1,dt*6);c.yaw=wrap(c.yaw+c.w*dt);
 const lag=sideways(k)||face!==null?1:Math.max(.15,Math.cos(wrap(c.hd-c.yaw)));c.u+=(U*lag-c.u)*Math.min(1,dt*3.5);const vx=Math.cos(c.hd)*c.u,vz=Math.sin(c.hd)*c.u;p[0]+=vx*dt;p[2]+=vz*dt;
 /* the feet do not slide: one round of steps carries it as far as the legs reach */
 const ax=sideways(k)?[Math.sin(-c.yaw),Math.cos(c.yaw)]:[Math.cos(c.yaw),Math.sin(c.yaw)],along=vx*ax[0]+vz*ax[1],turn=Math.abs(c.w)*.10;c.tail+=dt*6.283*(Math.sign(along||1)*Math.max(Math.abs(along),turn)/(.25*L));c.tail=((c.tail%6.2832)+6.2832)%6.2832;c.amp=clamp(.25+Math.max(c.u,turn)/.09,0,1.25);
 /* a crowd at a feeder climbs on itself */
 const near=c.far?0:smooth(S*1.7,S*.7,Math.hypot(p[0]-c.fx,p[2]));c.lift+=(near*c.up*c.up*Math.min(.36,(HEAP[c.f]||0)*.0062)-c.lift)*Math.min(1,dt*2.2);
 const e=.07,g=gnd(p[0],p[2]),sx=clamp((gnd(p[0]+e,p[2])-gnd(p[0]-e,p[2]))/(2*e),-1.1,1.1),sz=clamp((gnd(p[0],p[2]+e)-gnd(p[0],p[2]-e))/(2*e),-1.1,1.1),cy=Math.cos(c.yaw),sy=Math.sin(c.yaw),kk=Math.min(1,dt*7);
 c.pit+=(Math.atan(sx*cy+sz*sy)*.85+(c.lift>.03?.25*Math.sin(c.an*3):0)-c.pit)*kk;c.rol=(c.rol||0)+(-Math.atan(-sx*sy+sz*cy)*.85-(c.rol||0))*kk;
 const y=g+STAND[k]*L*(1-.06*Math.abs(Math.sin(c.tail)))+c.lift+.10*L*(Math.abs(sx)+Math.abs(sz))*.3;p[1]+=(y-p[1])*Math.min(1,dt*12)}
/* it has reached what it came for: the feeder glows, or the place lights up and says its name */
let NAMED=[];function arrive(c){if(!c.far){RP.glowF[c.f]=Math.min(6,RP.glowF[c.f]+.35);return}const y=gnd(c.fx,c.fz);RNG.push({p:[c.fx,y+.05,c.fz],l:1});for(let j=0;j<3&&SPK.length<300;j++)SPK.push({p:[c.fx,y+.04,c.fz],v:[R(-.10,.10),R(.16,.40),R(-.10,.10)],l:1,c:SPS.indexOf(c.sp)});
 NAMED=NAMED.filter(q=>q.n!==c.site.n);NAMED.push({n:c.site.n,sp:c.sp,p:[c.fx,y,c.fz],t:performance.now()/1000});if(NAMED.length>24)NAMED.shift()}
let HEAP=[];
/* a crowd is drawn a little smaller, so that the water still shows */
let crowd=1;const len=c=>(RP.calm?.30:.21)*crowd*c.sz*SCL[c.sp]*(PHONE?.92:1);
function apart(){const n=CR.length;for(const c of CR)c.px=c.py=c.pz=0;if(n>380)return;for(let i=0;i<n;i++){const a=CR[i],A=walks(KIND[a.sp]);if(!a.p)continue;for(let j=i+1;j<n;j++){const b=CR[j];if(!b.p)continue;const x=a.p[0]-b.p[0];if(x>.5||x<-.5)continue;const B=walks(KIND[b.sp]);if(A!==B)continue;const y=a.p[1]-b.p[1],z=a.p[2]-b.p[2],d=x*x+y*y+z*z,r=(len(a)+len(b))*(A?.40:.42);if(d<r*r&&d>1e-7){const q=(1-Math.sqrt(d)/r)*1.3/Math.sqrt(d);a.px+=x*q;a.py+=y*q;a.pz+=z*q;b.px-=x*q;b.py-=y*q;b.pz-=z*q}}}}

const air=(p,n)=>{for(let i=0;i<n&&AIR.length<240;i++)AIR.push({p:[p[0]+R(-.02,.02),p[1],p[2]+R(-.02,.02)],r:R(.006,.016),v:R(.10,.22),ph:R(0,6.283),l:1})};
const flatUpdate=update,flatPaint=paint,flatDrop=drop,flatSpec=specFrame,flatCard=card,flatTags=tags;
function update3(dt){const T=performance.now()/1000;camera(dt,T);tick(dt);crowd+=((CR.length>60?Math.max(.62,Math.pow(60/CR.length,.28)):1)-crowd)*Math.min(1,dt*.8);const SC={};for(const c of CR){if(!c.p)settle(c);if(c.st==='in'&&!c.pel){const k=c.sp+'|'+c.cohort,s=SC[k]||(SC[k]={x:0,y:0,z:0,a:0,b:0,n:0});s.x+=c.p[0];s.y+=c.p[1];s.z+=c.p[2];s.a+=Math.cos(c.yaw);s.b+=Math.sin(c.yaw);s.n++}}
 HEAP=[0,0,0,0,0,0];for(const c of CR)if(c.p&&walks(KIND[c.sp])&&!c.far&&Math.hypot(c.p[0]-c.fx,c.p[2])<feedSize()*1.6)HEAP[c.f]++;
 apart();for(const c of CR){(walks(KIND[c.sp])?walk:swim)(c,dt,T,SC);const q=project(...c.p);c.x=q[0];c.y=q[1];c.d=q[2];if(c.pel){const f=c.pel,wk=walks(KIND[c.sp]),q=len(c)*(wk?.2:.45),m=[c.p[0]+Math.cos(c.yaw)*q,wk?f.p[1]:c.p[1],c.p[2]+Math.sin(c.yaw)*q];if(Math.hypot(f.p[0]-m[0],f.p[1]-m[1],f.p[2]-m[2])<(wk?(f.p[1]<gnd(f.p[0],f.p[2])+.16?.11:0):KIND[c.sp]>=16?.10:.055)){f.gone=1;c.pel=null;eaten(c,f)}}}
 CR=CR.filter(c=>{const k=!(c.st==='out'&&Math.abs(c.p[0])>halfAt(c.p[2])+.5);if(!k)c.gone=1;return k});
 for(const f of FOOD){if(f.gone)continue;if(f.p[1]>FLOOR+.02){f.p[1]-=f.v*dt;f.p[0]+=Math.sin(f.ph+f.p[1]*9)*.018*dt*6;f.p[2]+=Math.cos(f.ph+f.p[1]*7)*.018*dt*6}else{f.land+=dt;if(f.land>12)f.gone=1}
  if(!f.taker||f.taker.gone||f.taker.pel!==f){let b=null,bd=MAPK>.5?4:1.1;for(const c of CR){if(c.pel||c.st==='out'||c.swirl>0||!c.p||walks(KIND[c.sp])&&f.p[1]>FLOOR+.95)continue;const d=(c.p[0]-f.p[0])**2+(c.p[1]-f.p[1])**2+(c.p[2]-f.p[2])**2;if(d<bd){bd=d;b=c}}if(b){b.pel=f;f.taker=b}}}
 FOOD=FOOD.filter(f=>!f.gone);AIR.forEach(b=>{b.p[1]+=b.v*dt;b.p[0]+=Math.sin(b.ph+b.p[1]*22)*.02*dt*3;b.l-=dt*.28});AIR=AIR.filter(b=>b.l>0&&b.p[1]<1.36);
 SPK.forEach(s=>{for(let i=0;i<3;i++){s.p[i]+=s.v[i]*dt;s.v[i]*=1-1.6*dt}s.l-=dt*1.2});SPK=SPK.filter(s=>s.l>0);RNG.forEach(r=>r.l-=dt*1.1);RNG=RNG.filter(r=>r.l>0)}
function eaten(c,f){FED++;air(f.p,5);RNG.push({p:[...f.p],l:.7});for(let j=0;j<8&&SPK.length<300;j++){const a=j/8*6.283;SPK.push({p:[...f.p],v:[Math.cos(a)*.22,R(-.1,.15),Math.sin(a)*.22],l:.8,c:SPS.indexOf(c.sp)})}chime(c.sp,true);try{if(navigator.vibrate&&navigator.userActivation&&navigator.userActivation.hasBeenActive)navigator.vibrate(7)}catch(e){}}
function drop3(x,y){const at=placeAt(x,y);if(at){const q=onMap(at.u,at.v);RNG.push({p:[q[0],gnd(...q)+.05,q[1]],l:1});say(PLACES().tell(at));return}const n=3+Math.floor(Math.random()*3),q=under(x,y,-.1);RNG.push({p:q,l:1});for(let i=0;i<n;i++)FOOD.push({p:[q[0]+R(-.05,.05),Math.max(q[1]+R(-.03,.03),FLOOR+.05),q[2]+R(-.12,.12)],v:R(.06,.11),ph:R(0,6.283),land:0});tone(880,.035,.25,'sine')}

/* ---------- what the page tells the water, every frame ---------- */
let QUAL=1;
const dimOf=c=>((FOCUS&&c.sp!==FOCUS)||(SEL&&c.sp!==SEL)?.13:1)*cityDim(c.sp)*(globalThis.ecReady?ecFoodDim(c.sp):1);
/* people are counted by the week; a day after the last count shows the last one */
function people(){const w=week()||GE.people.filter(w=>w.to<RP.day).at(-1);return w?Math.round(w.visits/7):0}
function frame(T){const [top,bot,light]=water(),diet=globalThis.ecReady?ecDiet():{missing:false},v=globalThis.ecReady?ecSelected():[0,0,0,0,0,0],mx=Math.max(1,...v),S=feedSize(),day=DAYS.indexOf(RP.day),hour=Math.min(23.99,RP.m/60),n=CR.length;bp=0;
 three(C.a,0,8);two(QUAL,0,2);two(light,0,2);two(hour,0,24);two(RP.storm||0,0,1);three(CAM.yaw%6.2831853>4?CAM.yaw-6.2831853:CAM.yaw<-4?CAM.yaw+6.2831853:CAM.yaw,-4,4);three(CAM.pitch,-2,2);three(CAM.dist,.5,8);CAM.look.forEach(v=>three(v,-4,4));rgb(top).forEach(x=>two(x,0,1));rgb(bot).forEach(x=>two(x,0,1));
 two(S,0,1);two(Math.max(1.2,C.a*1.5),0,8);two(day<0?93:day,0,93);const sh=RP.feedN[0]?RP.pay/RP.feedN[0]:0;two(RP.pay>0?Math.max(.12,sh):0,0,1);
 for(let f=0;f<6;f++)two(f===0&&diet.missing?0:v[f]?.18+.82*Math.log1p(v[f])/Math.log1p(mx):0,0,1);one((typeof EC==='object'&&EC.food!==null?EC.food:-1)+1);one(diet.missing?1:0);for(let f=0;f<6;f++)two(RP.glowF[f],0,6);for(const sp of SPS)two(RP.beat?RP.beat[sp]||0:0,0,1);two(people(),0,4095);two(mapR(),.5,3);three(mapZ(),-6,6);two(MAPK,0,1);two(CAM.over,0,1);
 const b=specBox();one(b?1:0);if(b){b.r.forEach(x=>two(x,-1,2));one(SPS.indexOf(SEL));three(wrap(SPIN.yaw),-4,4);two(SPIN.pitch,-2,2);one({gut:1,spine:2,fin:3,heart:4,tail:5}[LENS]||0);const v=specCam(SEL,b.w/b.h);three(v.far,0,12);two(v.sink,-1,1);two(0,0,1);two(v.lift,0,1)}
 const L=PHONE?700:1100,m=Math.min(n,L),nl=FOOD.length*2+AIR.length+SPK.length+RNG.length;two(m,0,4095);two(nl,0,4095);
 for(let i=0;i<m;i++){const c=CR[i],p=c.p,k=KIND[c.sp],e=smooth(halfAt(p[2])+.48,halfAt(p[2])+.12,Math.abs(p[0]));three(p[0],-6,6);three(p[1],-3,3);three(p[2],-6,6);
  two(c.yaw,-7,7);two(c.pit,-2,2);two(walks(k)?c.rol||0:k===18?0:clamp(-c.w*.22,-.6,.6),-2,2);one(SPS.indexOf(c.sp));two(len(c)*(c.far?lerp(.80,.55,CAM.over):1)*lerp(1,.55,CAM.near),0,1);two(c.tail,0,6.2831853);two(dimOf(c)*e,0,1);two(c.amp||0,0,3);two(walks(k)?c.cl||0:clamp(-c.w*.5,-1.15,1.15),-6,6)}
 const put=(p,s,col,a,k)=>{three(p[0],-6,6);three(p[1],-3,3);three(p[2],-6,6);two(s,0,1);one(col);two(a,0,1);one(k)};
 for(const f of FOOD){const a=Math.min(1,(12-f.land)/3);put(f.p,.055,18,.8*a,0);put(f.p,.034,18,a,2)}for(const a of AIR)put(a.p,a.r,17,Math.min(1,a.l*1.4),1);for(const s of SPK)put(s.p,.020+.012*s.l,s.c,s.l,0);for(const r of RNG)put(r.p,((1-r.l)*.20+.015)*lerp(1,.4,CAM.near),17,r.l*.7,4);
 return take()}

/* ---------- over the water: names, the gate, the way to the food ---------- */
function over(T){const g=tc;g.setTransform(DPR,0,0,DPR,0,0);g.globalCompositeOperation='source-over';g.globalAlpha=1;g.clearRect(0,0,TW,TH);const S=feedSize(),font='system-ui,-apple-system,"Noto Sans Thai","Noto Sans Myanmar",sans-serif';
 if(FOCUS||(globalThis.ecReady&&EC.food!==null)){let n=0;g.lineWidth=1;for(const c of CR){if(c.st!=='in'||c.pel||c.swirl>0||FOCUS&&c.sp!==FOCUS||EC.food!==null&&c.f!==EC.food||n++>26)continue;const a=c.p,t=c.T,m=[lerp(a[0],t[0],.6),lerp(a[1],t[1],.15),lerp(a[2],t[2],.6)],at=k=>project(...[0,1,2].map(i=>(1-k)*(1-k)*a[i]+2*k*(1-k)*m[i]+k*k*t[i]));
  g.strokeStyle=c.deny?'#ee8989':FOODCOL[c.f];g.globalAlpha=.34*cityDim(c.sp);g.setLineDash([2,5]);g.beginPath();for(let i=0;i<=12;i++){const q=at(i/12);i?g.lineTo(q[0],q[1]):g.moveTo(q[0],q[1])}g.stroke();g.setLineDash([]);const q=at((T*.55+c.ph)%1);g.globalAlpha=.95*cityDim(c.sp);foodShape(g,c.f,q[0],q[1],3.4,0)}}
 g.textAlign='center';g.textBaseline='middle';
 if(RP.pay>0){const q=project(feedW(0),FLOOR+1.55*S,0);g.globalAlpha=1;g.font='700 13px ui-monospace,Menlo,monospace';g.lineWidth=3;g.strokeStyle='rgba(20,2,6,.8)';g.strokeText('402',q[0],q[1]);g.fillStyle='#ff9d98';g.fillText('402',q[0],q[1])}
 const turned=smooth(.22,.42,Math.abs(wrap(CAM.yaw)));if(turned>.01){g.font=`600 12px ${font}`;for(let f=0;f<6;f++){const q=project(feedW(f),FLOOR+1.95*S,0);if(q[2]<.4||q[0]<0||q[0]>TW)continue;g.globalAlpha=turned*.95;g.lineWidth=3;g.strokeStyle='rgba(2,14,20,.8)';const t=s('f_'+FEED[f]);g.strokeText(t,q[0],q[1]);g.fillStyle=FOODCOL[f];g.fillText(t,q[0],q[1])}}
 if(MAPK>.5)names3(g,T,font);
 g.globalAlpha=1;g.textAlign='left';if(SEA.bare!==2)flatTags(g,T)}
/* on the map: the towns, and the places being read now */
function names3(g,T,font){const P=PLACES();if(!P)return;const boxes=[],cd=$('card');if(!cd.hidden){const a=cd.getBoundingClientRect(),b=tank.getBoundingClientRect();boxes.push([a.left-b.left+a.width/2,a.top-b.top+a.height/2,a.width,a.height])}const fits=(x,y,w,h)=>{if(x-w/2<4||x+w/2>TW-4||y<(CAM.over>.5?20:60)||y>TH-64)return false;for(const b of boxes)if(Math.abs(b[0]-x)<(b[2]+w)/2+6&&Math.abs(b[1]-y)<(b[3]+h)/2+2)return false;boxes.push([x,y,w,h]);return true},
  write=(t,x,y,c,a)=>{g.globalAlpha=a;g.lineWidth=3;g.strokeStyle='rgba(2,14,20,.82)';g.strokeText(t,x,y);g.fillStyle=c;g.fillText(t,x,y)},mob=TW<600,now=performance.now()/1000,open=smooth(.28,.60,CAM.pitch);
 g.textBaseline='middle';g.textAlign='center';const pin=P.pin();if(pin){const q=onMap(pin.u,pin.v),y=gnd(...q),a=project(q[0],y,q[1]),b=project(q[0],y+.24,q[1]);if(a[2]>.2){g.globalAlpha=.9;g.strokeStyle='#ffe7bd';g.lineWidth=1.5;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();g.font=`650 14px ${font}`;const w=g.measureText(pin.name).width;boxes.push([b[0],b[1]-10,w,18]);write(pin.name,clamp(b[0],w/2+8,TW-w/2-8),b[1]-10,'#ffe7bd',1)}}
 const towns=big=>{for(const m of P.marks){if((m.n===2)!==big)continue;const al=m.n===2?.8+.15*open:open*.8;if(al<.05||m.n<2&&CAM.over<.3&&mob)continue;const q=onMap(m.u,m.v),a=project(q[0],gnd(...q)+(m.n?.02:.05),q[1]);if(a[2]<.3)continue;const t=m.name(),z=m.n===2?14:12;g.font=`${m.n===0?'italic ':''}${m.n===2?650:500} ${z}px ${font}`;const w=g.measureText(t).width;if(fits(a[0],a[1]+12,w,z+2))write(t,a[0],a[1]+12,m.n?'#ffe1a0':'#bfe3d2',al)}};towns(true);if(SEA.bare===2)return;
 let n=0;NAMED=NAMED.filter(q=>now-q.t<(RP.calm?9:4));g.font=`600 ${mob?12:13}px ${font}`;for(let i=NAMED.length-1;i>=0&&n<(mob?4:CAM.over>.5?10:6);i--){const q=NAMED[i];if(FOCUS&&q.sp!==FOCUS||EC.food!==null&&EC.food!==1)continue;const a=project(...q.p),b=project(q.p[0],q.p[1]+.17,q.p[2]);if(a[2]<.3)continue;let t=P.name(q.n);if(t.length>30)t=t.slice(0,29)+'…';const w=g.measureText(t).width;if(!fits(b[0],b[1]-8,w,15))continue;n++;const al=Math.min(1,(now-q.t)*4,((RP.calm?9:4)-(now-q.t))*1.5)*cityDim(q.sp);
  g.globalAlpha=.55*al;g.strokeStyle=col(q.sp);g.lineWidth=1.2;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();write(t,b[0],b[1]-8,'#f2fbfb',al)}
 towns(false)}
/* the place nearest a finger, when the eye is over the map */
function placeAt(x,y){const P=PLACES();if(!P||!mapped()||CAM.over<.6)return null;let b=null,bd=20;for(const q of P.spots){const m=onMap(q.u,q.v),a=project(m[0],gnd(m[0],m[1])+.04,m[1]),d=Math.hypot(a[0]-x,a[1]-y);if(d<bd){bd=d;b=q}}return b}
let sent=0;function paint3(time){beats();if(!C.e)camera(0,time);const g=ground();if(g!==null){VM.floor.value=SEA.floor=g}if(CR.some(c=>!c.p))CR.forEach(c=>{if(!c.p)settle(c)});VM.frame.value=SEA.frame=frame(time);sent++;over(time);pace(time)}

/* ---------- the specimen turns in the same water, behind a window in the card ---------- */
const SPIN={yaw:0,pitch:.06,held:false,at:-99,oy:0,op:0,v:0};const VIEW={gut:[.12,.04],spine:[.30,.42],fin:[.05,.10],heart:[.62,.05],tail:[-.75,.10]};
function specBox(){const el=$('card');if(el.hidden||!SEL||SEA.bare)return null;const cv=el.querySelector('canvas.spec');if(!cv)return null;const r=cv.getBoundingClientRect(),t=$('tankBox').getBoundingClientRect(),k=el.getBoundingClientRect();if(!r.width||r.top<k.top-4||r.bottom>k.bottom+4)return null;return {cv,r:[(r.left-t.left)/t.width,(r.top-t.top)/t.height,r.width/t.width,r.height/t.height],w:r.width,h:r.height}}
/* how each body sits in its window: half its width, half its height, how far down, the side it shows, how high the eye is */
const POSE={10:[.60,.29,.03,.42,.40],11:[.50,.31,.06,1.12,.42],12:[.62,.39,.06,1.18,.26],13:[.50,.35,.0,1.02,.42],14:[.50,.34,.03,1.22,.26],15:[.50,.39,-.05,.72,.26],16:[.60,.27,0,.62,.52],17:[.60,.28,-.03,.30,.16],18:[.54,.34,.0,.22,.08],19:[.76,.30,.09,.16,.10]};
function specCam(sp,a){const tan=.24,P=POSE[KIND[sp]],p=Math.abs(Math.sin(SPIN.pitch));if(!P){const h=tall(sp);return {tan,lift:.10,sink:-h*.30+(KIND[sp]===5?.06:0),far:Math.max((.50+.09*Math.cos(SPIN.yaw))/(tan*a),(1.60*h+(KIND[sp]===5?.09:.03)+.40*p)/tan)}}
 const f=KIND[sp]<16?FEEL[sp]*.17:0;return {tan,lift:P[4],sink:P[2]-f*.55,far:Math.max(P[0]/(tan*a),(P[1]+f*.6+.22*p)/tan)*Math.hypot(1,0)}}
function spec3(T){const el=$('card');if(el.hidden||!SEL)return;const cv=el.querySelector('canvas.spec');if(!cv)return;if(cv.width!==1){cv.width=cv.height=1}
 el.style.setProperty('--ht',cv.offsetTop+'px');el.style.setProperty('--hh',cv.offsetHeight+'px');el.style.setProperty('--hl',cv.offsetLeft+'px');
 const now=performance.now()/1000,dt=Math.min(.05,now-(spec3.t||now));spec3.t=now;if(!SPIN.held){SPIN.oy+=SPIN.v*dt;SPIN.v*=Math.exp(-dt*2);if(now-SPIN.at>5){SPIN.oy=wrap(SPIN.oy);const k=1-Math.exp(-dt*1.2);SPIN.oy-=SPIN.oy*k;SPIN.op-=SPIN.op*k}}
 const P=POSE[KIND[SEL]],v=P?null:VIEW[LENS],ty=P?P[3]+(LENS?.16:.55)*Math.sin(now*.38):v?v[0]+.10*Math.sin(now*.6):.95*Math.sin(now*.38),tp=P?.03*Math.sin(now*.31):v?v[1]:.07+.06*Math.sin(now*.27),k=1-Math.exp(-dt*3);SPIN.by=(SPIN.by??ty)+(ty-(SPIN.by??ty))*k;SPIN.bp=(SPIN.bp??tp)+(tp-(SPIN.bp??tp))*k;SPIN.yaw=SPIN.by+SPIN.oy;SPIN.pitch=clamp(SPIN.bp+SPIN.op,-.9,.9)}
/* where a place on the body lands in the window; same camera as rive/sea.as */
function specAt(sp,x,y,w,h,z=0){const a=w/h,{tan,far,lift,sink}=specCam(sp,a),cp=Math.cos(SPIN.pitch),sp_=Math.sin(SPIN.pitch),cy=Math.cos(SPIN.yaw),sy=Math.sin(SPIN.yaw),X=[cy*cp,sp_,sy*cp],Y=[-cy*sp_,cp,-sy*sp_],Z=[-sy,0,cy],q=[0,1,2].map(i=>X[i]*x+Y[i]*y+Z[i]*z);q[1]+=sink;
 const e=[0,lift*far,far+.10*Math.abs(sy)],d=Math.hypot(...e),f=e.map(v=>-v/d),u=[0,-f[2],f[1]],r=q.map((v,i)=>v-e[i]),k=r[0]*f[0]+r[1]*f[1]+r[2]*f[2];return [(1+r[0]/(k*tan*a))*w/2,(1-(r[1]*u[1]+r[2]*u[2])/(k*tan))*h/2]}
/* where a finger finds each organ: [x,y,z] on the body, the same points as rive/beasts.as */
const line=(a,b,n=6)=>Array.from({length:n+1},(_,i)=>a.map((v,j)=>v+(b[j]-v)*i/n)),both=L=>L.flatMap(([x,y,z])=>[[x,y,z],[x,y,-z]]);
const WHERE={10:{gut:line([-.3,0,0],[.14,.01,0]),spine:line([-.32,.06,0],[.2,.1,0]),fin:both(line([.18,-.05,.19],[0,-.05,.2],4)),heart:[[.085,.062,0]],tail:both(line([.26,.03,.12],[.52,.06,.1],4))},
 11:{gut:line([.04,0,-.18],[.04,0,.18]),spine:line([-.14,.1,0],[.12,.12,0]),fin:both(line([.12,0,.36],[-.12,0,.36],4)),heart:[[-.065,.045,0]],tail:both([[.26,-.01,.21],[.33,-.03,.12],[.2,0,.26]])},
 12:{gut:line([0,0,-.08],[0,0,.08]),spine:line([-.1,.08,0],[.1,.06,0]),fin:both([[.15,.2,.25],[.02,.2,.3],[-.1,.2,.3],[.25,.05,.4],[0,.05,.5],[-.1,.05,.48]]),heart:[[-.06,.036,0]],tail:both([[.23,.03,.17],[.35,-.05,.12],[.43,-.1,.08]])},
 13:{gut:line([-.03,0,-.11],[-.03,0,.11]),spine:line([-.14,.1,0],[.1,.08,0]),fin:both([[.14,.09,.22],[0,.09,.24],[-.1,.09,.22],[.2,-.05,.32],[-.12,-.05,.32]]),heart:[[-.095,.045,0]],tail:both([[.19,.01,.15],[.28,-.03,.1],[.36,-.05,.06]])},
 14:{gut:line([0,0,-.16],[0,0,.16]),spine:line([-.13,.1,0],[.1,.1,0]),fin:both([[.06,.05,.26],[-.1,.05,.26],[.1,-.06,.35],[-.15,-.06,.34]]),heart:[[-.085,.04,0]],tail:[[.2,0,.21],[.28,0,.1],[.33,0,-.05],[.36,0,-.2],[.2,-.04,-.13]]},
 15:{gut:line([-.02,0,0],[.17,-.01,0]),spine:line([-.22,.28,0],[0,.16,0]),fin:both([[.2,.04,.18],[.1,.04,.2],[.3,-.06,.28],[.06,-.06,.3]]),heart:[[.03,.05,0]],tail:both([[.24,-.03,.1],[.33,-.06,.07],[.4,-.08,.06]])},
 16:{gut:line([-.22,.01,0],[.14,.014,0]),spine:line([-.22,.09,0],[.16,.09,0]),fin:both(line([.18,0,.17],[-.24,0,.12],5).concat([[0,.01,.23]])),heart:[[.075,.07,0]],tail:both([[.18,-.01,.28],[.15,-.02,.38],[.05,-.02,.47]])},
 17:{gut:line([.1,.03,0],[.375,.046,0]),spine:line([.16,.15,0],[.38,.13,0]),fin:line([-.1,0,0],[-.5,0,0],4).concat(both([[-.2,.1,.1],[-.35,.1,.1],[-.2,-.1,.1],[-.35,-.1,.1]])),heart:[[.215,.112,0]],tail:both([[.045,.06,.07]])},
 18:{gut:line([-.05,-.08,0],[.165,-.085,0]),spine:line([-.3,.1,0],[.06,.26,0]).concat([[-.15,-.08,0],[-.1,.12,0],[-.26,.22,0],[-.12,.34,0]]),fin:line([.25,-.1,0],[.46,-.14,0],4),heart:[[.02,0,0]],tail:[[.07,.09,0],[.18,.03,0]]},
 19:{gut:line([.08,.01,0],[-.8,.01,0],10),spine:line([.06,-.14,0],[-.8,-.12,0],8),fin:line([.44,0,0],[.11,0,0],5),heart:[[.47,-.03,0]],tail:[[.5,.01,0]]}};
function organ3(sp,px,py,w,h){const M=morph(sp),P=[],k=KIND[sp],ox=k===19?.165:0;if(WHERE[k]){for(const o in WHERE[k])for(const q of WHERE[k][o])P.push([o,q[0]+ox,q[1],q[2],o==='heart'?.55:1])}
 else{const U=u=>P0+(P1-P0)*u,H=tall(sp),q=H/M.h;for(let i=0;i<=8;i++){const u=.14+.5*i/8;P.push(['gut',U(u),-.16*H,0,1]);const v=.06+.74*i/8;P.push(['spine',U(v),.56*M.f(v)*q,0,1]);const t=.3+.48*i/8;P.push(['fin',U(t),M.f(t)*q+H*.38,0,1])}
 P.push(['heart',M.heart[0],-M.heart[1]*q,0,.6],['tail',-.40,0,0,.8],['tail',-.47,H*.7,0,.8],['tail',-.47,-H*.7,0,.8])}
 let b=null,bd=46;for(const [o,x,y,z,m] of P){const q=specAt(sp,x,y,w,h,z),d=Math.hypot(q[0]-px,q[1]-py)*m;if(d<bd){bd=d;b=o}}return b}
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
const VM={};let rive=null,cvs=null;const SEA=globalThis.SEA={ready:false,on:false,C,CAM,SPIN,project,under,specAt,organ3,specCam,KIND,SCL,FEEL,gnd,feedW,settle,ms:0,stat,get q(){return QUAL},shot:null};
function start(){if(SEA.on)return;SEA.on=true;document.body.classList.add('sea');update=update3;paint=paint3;drop=drop3;specFrame=spec3;card=card3;camera(0,performance.now()/1000);CR.forEach(c=>{if(!c.p)settle(c)});SPARKS=[];RIP=[];PEL=[];BUB=[];groundOf=undefined;SEA.map_=null;VM.stat.value=SEA.stat_=stat();QUAL=BUDGET();hands();card();paint(performance.now()/1000);
 if($('seaKey'))$('seaKey').hidden=false;setTimeout(()=>{if(SEA.on&&!SEL)say(s('sea_drag'))},9000)}
function stop(){if(!SEA.on)return;SEA.on=false;document.body.classList.remove('sea');update=flatUpdate;paint=flatPaint;drop=flatDrop;specFrame=flatSpec;card=flatCard;spawn=flatSpawn;try{rive&&rive.cleanup()}catch(e){}cvs&&cvs.remove();if($('seaKey'))$('seaKey').hidden=true;seek(RP.m);card()}
/* one picture of the water and what is written on it, for the share card */
SEA.shot=(plain=false)=>new Promise(done=>{const c=document.createElement('canvas');c.width=tank.width;c.height=tank.height;const g=c.getContext('2d');let n=0;SEA.bare=plain?2:1;const go=()=>{if(n<3){n++;requestAnimationFrame(go);return}g.clearRect(0,0,c.width,c.height);g.drawImage(cvs,0,0,c.width,c.height);const a=g.getImageData(c.width>>1,c.height>>1,1,1).data[3];if(a||n++>12){g.drawImage(tank,0,0);SEA.bare=0;done(c)}else setTimeout(()=>requestAnimationFrame(go),0)};requestAnimationFrame(go)});
function fitCanvas(){if(!rive)return;rive.layout=new SEA.R.Layout({fit:SEA.R.Fit.Layout,alignment:SEA.R.Alignment.Center,layoutScaleFactor:Math.min(devicePixelRatio||1,2)});rive.resizeDrawingSurfaceToCanvas(Math.min(devicePixelRatio||1,2));QUAL=Math.min(QUAL,BUDGET())}
function load(){const t=document.createElement('canvas');if(!t.getContext('webgl2'))return;const el=document.createElement('script');el.src=BASE+'rive.js';el.onload=()=>{const Rv=SEA.R=globalThis.rive;if(!Rv)return;Rv.RuntimeLoader.setWasmUrl(BASE+'rive.wasm');if(Rv.RuntimeLoader.setWasmFallbackUrl)Rv.RuntimeLoader.setWasmFallbackUrl(BASE+'rive_fallback.wasm');
  cvs=document.createElement('canvas');cvs.className='seawater';cvs.setAttribute('aria-hidden','true');tank.before(cvs);
  rive=SEA.rive=new Rv.Rive({src:BASE+'sea.riv',canvas:cvs,artboard:'Sea',stateMachine:'Sea Machine',autoplay:true,autoBind:true,enableGPUCanvas:true,
   onLoad:()=>{const v=rive.viewModelInstance;if(!v){cvs.remove();return}VM.stat=v.string('stat');VM.floor=v.string('floor');VM.frame=v.string('frame');VM.map=v.string('map');VM.spots=v.string('spots');const r=v.number('ready');r.on(()=>{if(r.value>0&&!SEA.ready){SEA.ready=true;CAM.from=performance.now()/1000}});fitCanvas();start()},
   onLoadError:()=>{cvs.remove();cvs=null}})};document.head.append(el);
 new ResizeObserver(()=>setTimeout(fitCanvas,80)).observe($('tankBox'))}
SEA.VM=VM;SEA.ground=k=>{if(k&&k!==FLOORIS){FLOORIS=k;groundOf=undefined;NAMED=[]}return FLOORIS};SEA.placeAt=placeAt;SEA.onMap=onMap;SEA.start=start;SEA.stop=stop;
Object.assign(S.en,{sea_drag:'Drag across the water to turn it.'});
Object.assign(S.th,{sea_drag:'ลากบนผิวน้ำเพื่อหมุนทะเล'});
Object.assign(S.my,{sea_drag:'ပင်လယ်ကို လှည့်ရန် ရေပေါ်တွင် ဆွဲပါ။'});
{const t=texts;texts=function(){t();if($('seaKey'))$('seaKey').textContent=s('sea_key')};if($('seaKey'))$('seaKey').textContent=s('sea_key')}
if(Q.has('dry')){CAM.from=1e-9;VM.stat={};VM.floor={};VM.frame={};VM.map={};VM.spots={};cvs=document.createElement('canvas');start();return}
if(document.readyState==='complete')load();else addEventListener('load',()=>setTimeout(load,60));
})();

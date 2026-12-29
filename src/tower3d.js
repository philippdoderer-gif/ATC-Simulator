/* 3D tower view Munich. Map: x east, y north (m) -> three (x, up, -y) */
const T=THREE,$=id=>document.getElementById(id);
const R=new T.WebGLRenderer({antialias:true,logarithmicDepthBuffer:true});R.setPixelRatio(Math.min(devicePixelRatio,1.5));document.body.prepend(R.domElement);
const S=new T.Scene();S.background=new T.Color(0x9cc4e8);S.fog=new T.Fog(0x9cc4e8,3500,14000);
const cam=new T.PerspectiveCamera(55,1,1,30000);
const size=()=>{R.setSize(innerWidth,innerHeight);cam.aspect=innerWidth/innerHeight;cam.updateProjectionMatrix()};onresize=size;size();
S.add(new T.HemisphereLight(0xffffff,0x55663f,1.6));const sun=new T.DirectionalLight(0xffffff,1.4);sun.position.set(2000,3000,1000);S.add(sun);
const mat=c=>new T.MeshLambertMaterial({color:c});
function flat(pts,y,color){const s=new T.Shape();for(let i=0;i<pts.length;i+=2)i?s.lineTo(pts[i],pts[i+1]):s.moveTo(pts[i],pts[i+1]);
 const g=new T.ShapeGeometry(s);g.rotateX(-Math.PI/2);const m=new T.Mesh(g,mat(color));m.position.y=y;S.add(m);return m}
function strip(x1,y1,x2,y2,w,y,color){const dx=x2-x1,dy=y2-y1,l=Math.hypot(dx,dy),g=new T.PlaneGeometry(l,w);g.rotateX(-Math.PI/2);
 const m=new T.Mesh(g,mat(color));m.position.set((x1+x2)/2,y,-(y1+y2)/2);m.rotation.y=Math.atan2(dy,dx);S.add(m);return m}
function block(pts,h,color){const s=new T.Shape();for(let i=0;i<pts.length;i+=2)i?s.lineTo(pts[i],pts[i+1]):s.moveTo(pts[i],pts[i+1]);
 const g=new T.ExtrudeGeometry(s,{depth:h,bevelEnabled:false});g.rotateX(-Math.PI/2);S.add(new T.Mesh(g,mat(color)))}
const ground=new T.Mesh(new T.PlaneGeometry(40000,40000).rotateX(-Math.PI/2),mat(0x5d7d45));ground.position.y=-1;S.add(ground);
M.ap.forEach(p=>flat(p,0,0x8b8f94));
M.tp.forEach(t=>{strip(t[0],t[1],t[2],t[3],23,.2,0x6f747b);strip(t[0],t[1],t[2],t[3],1,.5,0xf2c230)});
M.rw.forEach(r=>{const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l;
 strip(ax,ay,bx,by,r.w,.8,0x2c2f34);
 for(let d=200;d<l-200;d+=60)strip(ax+ux*d,ay+uy*d,ax+ux*(d+30),ay+uy*(d+30),1.5,1.1,0xffffff);
 for(const[px,py,sg] of [[ax,ay,1],[bx,by,-1]])for(let k=-22;k<=22;k+=6){if(!k)continue;const qx=px+sg*ux*15-uy*k,qy=py+sg*uy*15+ux*k;strip(qx,qy,qx+sg*ux*40,qy+sg*uy*40,2.5,1.1,0xffffff)}});
M.bd.forEach(p=>block(p,14,0xc9c3b6));M.tm.forEach(p=>block(p,24,0xdfe6ee));
/* tower (position approximated) */
const TW=new T.Vector3(-560,82,0);
{const sh=new T.Mesh(new T.CylinderGeometry(6,8,72,12),mat(0xe8e8e8));sh.position.set(TW.x,36,TW.z);S.add(sh)}
/* aircraft: simple own low-poly model, nose along +x */
function plane(color){const g=new T.Group(),w=mat(0xf4f6f8),c=mat(color),add=(geo,m,x,y,z)=>{const o=new T.Mesh(geo,m);o.position.set(x,y,z);g.add(o);return o};
 add(new T.CylinderGeometry(2.2,2.2,32,10).rotateZ(Math.PI/2),w,0,4,0);add(new T.ConeGeometry(2.2,6,10).rotateZ(-Math.PI/2),w,19,4,0);
 add(new T.ConeGeometry(2.2,9,10).rotateZ(Math.PI/2),w,-20.5,4,0);add(new T.BoxGeometry(6,.6,34),w,0,3.5,0);add(new T.BoxGeometry(3,.4,12),w,-19,4.5,0);
 add(new T.BoxGeometry(6,8,.6),c,-19,9,0);for(const z of[-7,7])add(new T.CylinderGeometry(1.2,1.2,5,8).rotateZ(Math.PI/2),c,2,2,z);
 const b=add(new T.SphereGeometry(.9),new T.MeshBasicMaterial({color:0xff2222}),0,7,0);g.userData.beacon=b;g.scale.setScalar(1.4);S.add(g);return g}
/* parked aircraft on some stands */
M.st.filter((s,i)=>i%4===0).forEach((s,i)=>{const g=plane([0x0a1f5c,0x8a1253,0x00a1e4,0xc8102e][i%4]);g.position.set(s[0],0,-s[1]);g.rotation.y=(90-s[3])*Math.PI/180;g.userData.beacon.visible=false});
/* runways in use: westbound 26R / 26L */
const RW={};for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(ax-bx,ay-by);RW[r.n2]={x:bx,y:by,ux:(ax-bx)/l,uy:(ay-by)/l,len:l,name:r.n2}}
const AIRLINES=[['DLH','Lufthansa',0x0a1f5c],['EWG','Eurowings',0x8a1253],['BAW','Speedbird',0x1b3c8c],['AUA','Austrian',0xc8102e],['SWR','Swiss',0xd52b1e],['KLM','KLM',0x00a1e4]];
let P=[],score=0,sel=null,track=false;
const pts=n=>{score+=n;$('sc').textContent=score};
const DIG=['zero','one','two','three','four','five','six','seven','eight','niner'],say=s=>String(s).split('').map(c=>DIG[+c]).join(' ');
const rwSay=n=>say(n.slice(0,2))+(n[2]==='R'?' right':' left');
function log(who,msg){const d=document.createElement('div');d.textContent=who+': '+msg;$('log').append(d);$('log').scrollTop=1e9}
function radio(p,msg){log(p.cs,msg);if(window.speechSynthesis){const u=new SpeechSynthesisUtterance(msg+', '+p.tel+' '+say(p.num));u.lang='en-GB';u.rate=1.1;speechSynthesis.speak(u)}}
function pos(p,d,side,alt){const r=RW[p.rw];p.g.position.set(r.x+r.ux*d-r.uy*side,alt,-(r.y+r.uy*d+r.ux*side));p.g.rotation.y=Math.atan2(r.uy,r.ux)}
function spawn(dep){const a=AIRLINES[Math.random()*AIRLINES.length|0];let num;do num=String(100+Math.random()*900|0);while(P.some(p=>p.num===num));
 const rw=dep?'26L':'26R';if(dep&&P.some(p=>p.st==='hold'&&p.rw===rw))return;
 const p={tel:a[1],num,cs:a[0]+num,rw,dep,g:plane(a[2]),d:dep?40:-6000,v:dep?0:75,st:dep?'hold':'final',side:dep?(rw==='26L'?-90:90):0,clr:false,off:0};
 P.push(p);radio(p,dep?`Tower, holding short runway ${rwSay(rw)}, ready for departure`:`Tower, on final runway ${rwSay(rw)}`);strips()}
function drop(p){S.remove(p.g);P.splice(P.indexOf(p),1);if(sel===p)sel=null;strips()}
const ONRW=['lineup','lined','takeoff','rollout'];
const busy=(rw,me)=>P.some(o=>o!==me&&o.rw===rw&&(ONRW.includes(o.st)||o.st==='vacate'&&Math.abs(o.off)<80));
function command(p,c){
 if(c==='land'){if(p.st!=='final')return radio(p,'Unable, we are not on final');p.clr=true;radio(p,'Cleared to land runway '+rwSay(p.rw))}
 else if(c==='lineup'){if(p.st!=='hold')return radio(p,'Unable');if(busy(p.rw,p))pts(-50);p.st='lineup';radio(p,'Lining up and waiting runway '+rwSay(p.rw))}
 else if(c==='takeoff'){if(!['hold','lineup','lined'].includes(p.st))return radio(p,'Unable');
  const arr=P.some(o=>o.st==='final'&&o.rw===p.rw&&o.d>-1500);if(busy(p.rw,p)||arr){pts(-50);return radio(p,'Negative, runway is not clear')}
  p.clr=true;if(p.st==='hold')p.st='lineup';radio(p,'Cleared for takeoff runway '+rwSay(p.rw))}
 else if(c==='go'){if(p.st!=='final')return radio(p,'Unable');p.st='goaround';radio(p,'Going around')}
 strips()}
/* understand a transmission */
function parse(raw){let s=' '+raw.toLowerCase().replace(/[.,!?-]/g,' ')+' ';
 const W={zero:0,one:1,won:1,two:2,three:3,tree:3,four:4,five:5,fife:5,six:6,seven:7,eight:8,nine:9,niner:9};
 s=s.replace(/[a-z]+/g,w=>w in W?W[w]:w).replace(/(\d)\s+(?=\d)/g,'$1');
 let rw=null;s=s.replace(/(?:runway\s*)?\b26\s*(right|left|r|l)\b|runway\s+(\d\d)\s*(right|left)?/,(m,a,n,b)=>{rw=(a?'26':n)+((a||b||'?')[0]).toUpperCase();return ' '});
 const nums=s.match(/\d+/g)||[];let p=P.find(x=>nums.some(n=>n.endsWith(x.num)));
 if(!p&&!nums.length){const m=P.filter(x=>s.includes(x.tel.toLowerCase()));if(m.length===1)p=m[0];else if(sel&&!m.length&&!/lufthansa|eurowings|speedbird|austrian|swiss|klm/.test(s))p=sel}
 const c=/go\s*around/.test(s)?'go':/line\s*up|lineup/.test(s)?'lineup':/take\s*off|takeoff/.test(s)?'takeoff':/\bland/.test(s)?'land':null;
 if(!p)return log('TOWER','(no aircraft with that callsign)');
 if(!c)return radio(p,'Say again');
 if(rw&&rw!==p.rw&&c!=='go')return radio(p,'Confirm runway? We are for runway '+rwSay(p.rw));
 command(p,c)}
const transmit=t=>{log('You',t);parse(t)};
function strips(){$('strips').innerHTML='<b>Flight strips</b>';for(const p of P){const d=document.createElement('div');d.className='s'+(p.dep?' dep':'')+(p===sel?' sel':'');
 d.textContent=`${p.cs} (${p.tel} ${p.num}) · RWY ${p.rw} · ${p.st}${p.clr?' ✓':''}`;d.onclick=()=>{sel=p;strips()};$('strips').append(d)}}
document.querySelectorAll('[data-c]').forEach(b=>b.onclick=()=>{if(!sel)return log('TOWER','(select a flight strip first)');transmit(`${sel.tel} ${sel.num} ${b.dataset.c}`)});
$('f').onsubmit=e=>{e.preventDefault();const t=$('txt').value.trim();if(t)transmit(t);$('txt').value=''};
/* push to talk */
const SR=window.SpeechRecognition||window.webkitSpeechRecognition;let rec=null;
function talk(){if(rec)return;if(!SR)return log('TOWER','(speech recognition needs Chrome or Edge)');speechSynthesis.cancel();
 rec=new SR();rec.lang='en-US';rec.onresult=e=>transmit(e.results[0][0].transcript);rec.onerror=e=>log('TOWER','(microphone: '+e.error+')');rec.onend=()=>{rec=null;$('ptt').classList.remove('on')};rec.start();$('ptt').classList.add('on')}
const stop=()=>rec&&rec.stop();
$('ptt').onpointerdown=talk;$('ptt').onpointerup=$('ptt').onpointerleave=stop;
onkeydown=e=>{if(e.code==='Space'&&e.target.tagName!=='INPUT'){e.preventDefault();if(!e.repeat)talk()}};onkeyup=e=>{if(e.code==='Space')stop()};
/* camera: look around from the cab */
let yaw=-Math.PI/2,pitch=-.09,drag=null;const cv=R.domElement;
const fingers=new Map();let pinch=0;
const zoom=f=>{cam.fov=Math.max(6,Math.min(75,cam.fov*f));cam.updateProjectionMatrix()};
cv.onpointerdown=e=>{fingers.set(e.pointerId,[e.clientX,e.clientY]);cv.setPointerCapture(e.pointerId);pinch=0;drag=[e.clientX,e.clientY]};
cv.onpointerup=cv.onpointercancel=e=>{fingers.delete(e.pointerId);pinch=0;drag=null};
cv.onpointermove=e=>{if(!fingers.has(e.pointerId))return;fingers.set(e.pointerId,[e.clientX,e.clientY]);
 if(fingers.size>1){const[a,b]=[...fingers.values()],d=Math.hypot(a[0]-b[0],a[1]-b[1]);if(pinch&&d)zoom(pinch/d);pinch=d;drag=null;return}
 if(!drag)return;track=false;const k=cam.fov/55*.004;yaw+=(e.clientX-drag[0])*k;pitch=Math.max(-1.2,Math.min(.5,pitch+(e.clientY-drag[1])*k));drag=[e.clientX,e.clientY]};
cv.onwheel=e=>zoom(e.deltaY>0?1.1:.9);
$('bino').onclick=()=>{if(sel){track=true;cam.fov=14;cam.updateProjectionMatrix()}};
function step(dt){for(const p of[...P]){const r=RW[p.rw];
 if(p.st==='final'){p.d+=p.v*dt;const alt=Math.max(2,(300-p.d)*.0524);
  if(!p.clr&&p.d>-900){p.st='goaround';radio(p,'No landing clearance, going around');pts(-25)}
  else if(p.d>-700&&busy(p.rw,p)){p.st='goaround';radio(p,'Runway occupied, going around');pts(-50)}
  else if(p.d>=300){p.st='rollout';pts(100);strips()}
  pos(p,p.d,0,p.st==='rollout'?0:alt)}
 else if(p.st==='goaround'){p.d+=85*dt;pos(p,p.d,0,p.g.position.y+12*dt);if(p.d>r.len+3000)drop(p)}
 else if(p.st==='rollout'){p.v=Math.max(12,p.v-3*dt);p.d+=p.v*dt;pos(p,p.d,0,0);if(p.v<=12){p.st='vacate';strips()}}
 else if(p.st==='vacate'){p.off+=(p.rw.endsWith('R')?1:-1)*12*dt;pos(p,p.d,p.off,0);p.g.rotation.y+=(p.off>0?1:-1)*Math.PI/2;if(Math.abs(p.off)>220)drop(p)}
 else if(p.st==='lineup'){p.side-=Math.sign(p.side)*Math.min(Math.abs(p.side),14*dt);pos(p,p.d,p.side,0);if(p.side){p.g.rotation.y+=p.rw==='26L'?Math.PI/2:-Math.PI/2}else{p.st=p.clr?'takeoff':'lined';strips()}}
 else if(p.st==='lined'){pos(p,p.d,0,0);if(p.clr){p.st='takeoff';strips()}}
 else if(p.st==='takeoff'){p.v=Math.min(95,p.v+3*dt);p.d+=p.v*dt;pos(p,p.d,0,p.v>75?p.g.position.y+14*dt:0);if(p.d>r.len+2500){pts(100);drop(p)}}
 else pos(p,p.d,p.side,0),p.g.rotation.y+=p.rw==='26L'?Math.PI/2:-Math.PI/2}}
let last=performance.now(),tA=3,tD=12,time=0;
R.setAnimationLoop(now=>{const dt=Math.min(.1,(now-last)/1000);last=now;time+=dt;
 if((tA-=dt)<0){tA=70+Math.random()*40;if(P.length<6)spawn(false)}if((tD-=dt)<0){tD=60+Math.random()*40;if(P.length<6)spawn(true)}
 step(dt);P.forEach(p=>p.g.userData.beacon.visible=time%1<.2);
 cam.position.copy(TW);if(track&&sel){cam.lookAt(sel.g.position)}else{cam.lookAt(TW.x+Math.cos(pitch)*Math.sin(yaw+Math.PI),TW.y+Math.sin(pitch),TW.z+Math.cos(pitch)*Math.cos(yaw+Math.PI))}
 R.render(S,cam)});
window.dbg={P,step,spawn,parse,get score(){return score}};

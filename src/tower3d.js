/* 3D tower view Munich. Map: x east, y north (m) -> three (x, up, -y) */
const T=THREE,$=id=>document.getElementById(id);
let HQ=matchMedia('(pointer:fine)').matches;try{const q=localStorage.getItem('t3d-q');if(q)HQ=q==='high'}catch(e){}
const R=new T.WebGLRenderer({antialias:true,logarithmicDepthBuffer:true,powerPreference:'high-performance'});R.setPixelRatio(Math.min(devicePixelRatio,HQ?1.25:1));document.body.prepend(R.domElement);R.shadowMap.enabled=true;R.shadowMap.type=T.PCFSoftShadowMap;R.toneMapping=T.ACESFilmicToneMapping;R.toneMappingExposure=1.05;
const S=new T.Scene();S.background=new T.Color(0x9cc4e8);S.fog=new T.Fog(0x9cc4e8,3500,14000);
const cam=new T.PerspectiveCamera(55,1,1,30000);
const size=()=>{R.setSize(innerWidth,innerHeight);cam.aspect=innerWidth/innerHeight;cam.updateProjectionMatrix()};onresize=size;size();
const hemi=new T.HemisphereLight(0xffffff,0x55663f,1.6);S.add(hemi);const sun=new T.DirectionalLight(0xffffff,1.4);sun.position.set(1400,1500,900);sun.castShadow=true;sun.shadow.mapSize.setScalar(HQ?4096:2048);Object.assign(sun.shadow.camera,{left:-1800,right:1800,top:1800,bottom:-1800,near:100,far:6000});sun.shadow.bias=-.0004;sun.shadow.normalBias=2;S.add(sun);
const mat=c=>new T.MeshLambertMaterial({color:c});
function flat(pts,y,color){const s=new T.Shape();for(let i=0;i<pts.length;i+=2)i?s.lineTo(pts[i],pts[i+1]):s.moveTo(pts[i],pts[i+1]);
 const g=new T.ShapeGeometry(s);g.rotateX(-Math.PI/2);const m=new T.Mesh(g,mat(color));m.position.y=y;S.add(m);return m}
function strip(x1,y1,x2,y2,w,y,color){const dx=x2-x1,dy=y2-y1,l=Math.hypot(dx,dy),g=new T.PlaneGeometry(l,w);g.rotateX(-Math.PI/2);
 const m=new T.Mesh(g,mat(color));m.position.set((x1+x2)/2,y,-(y1+y2)/2);m.rotation.y=Math.atan2(dy,dx);S.add(m);return m}
function tex(w,h,draw){const c=document.createElement('canvas');c.width=w;c.height=h;draw(c.getContext('2d'),w,h);const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;t.anisotropy=8;return t}
const winTex=lit=>{const t=tex(64,64,x=>{x.fillStyle=lit?'#000':'#cfd3d8';x.fillRect(0,0,64,64);for(let i=0;i<4;i++){x.fillStyle=lit?(i%3===1?'#000':'#ffd98a'):'#3d5a78';x.fillRect(i*16+3,18,11,30)}});t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(1/16,1/7);return t};
const wall=new T.MeshLambertMaterial({map:winTex(false),emissiveMap:winTex(true),emissive:0xffffff,emissiveIntensity:0}),roof=mat(0x9aa0a6),unit=mat(0x70767d);
const glassTex=lit=>{const t=tex(256,256,x=>{if(lit){x.fillStyle='#000';x.fillRect(0,0,256,256);for(let i=0;i<8;i++)for(let k=0;k<3;k++)if(Math.random()<.7){x.fillStyle=`rgba(255,214,140,${.45+Math.random()*.5})`;x.fillRect(i*32+2,40+k*66,28,56)}return}
 const g=x.createLinearGradient(0,0,0,256);g.addColorStop(0,'#9fc0da');g.addColorStop(.5,'#48657f');g.addColorStop(1,'#6d8ca6');x.fillStyle=g;x.fillRect(0,0,256,256);
 for(let i=0;i<8;i++){x.fillStyle=`rgba(255,255,255,${Math.random()*.18})`;x.fillRect(i*32,30,32,200)}
 x.fillStyle='#dfe4e8';x.fillRect(0,0,256,28);x.fillStyle='#aeb6bd';for(let i=0;i<=256;i+=32)x.fillRect(i-1,28,3,228);for(const y of[96,164,230])x.fillRect(0,y,256,5)});t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(1/24,1/24);return t};
const glass=new T.MeshStandardMaterial({map:glassTex(false),emissiveMap:glassTex(true),emissive:0xffffff,emissiveIntensity:0,roughness:.35,metalness:.25});
function block(pts,h,face=wall){const s=new T.Shape();for(let i=0;i<pts.length;i+=2)i?s.lineTo(pts[i],pts[i+1]):s.moveTo(pts[i],pts[i+1]);
 const g=new T.ExtrudeGeometry(s,{depth:h,bevelEnabled:false});g.rotateX(-Math.PI/2);{const p=g.attributes.position,col=[];for(let i=0;i<p.count;i++){const v=p.getY(i)<.5?.45:1;col.push(v,v,v)}g.setAttribute('color',new T.Float32BufferAttribute(col,3))}face.vertexColors=roof.vertexColors=true;S.add(new T.Mesh(g,[roof,face]));
 let x=0,y=0;const n=pts.length/2;for(let i=0;i<pts.length;i+=2){x+=pts[i]/n;y+=pts[i+1]/n}
 const u=new T.Mesh(new T.BoxGeometry(8,3,6),unit);u.position.set(x,h+1.5,-y);S.add(u)}
const ground=new T.Mesh(new T.PlaneGeometry(40000,40000).rotateX(-Math.PI/2),mat(0x5d7d45));ground.position.y=-1;S.add(ground);
M.ap.forEach(p=>flat(p,0,0x8b8f94));
M.tp.forEach(t=>{strip(t[0],t[1],t[2],t[3],23,.2,0x6f747b);strip(t[0],t[1],t[2],t[3],1,.5,0xf2c230)});
M.rw.forEach(r=>{const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l;
 strip(ax,ay,bx,by,r.w,.8,0x2c2f34);
 for(let d=200;d<l-200;d+=60)strip(ax+ux*d,ay+uy*d,ax+ux*(d+30),ay+uy*(d+30),1.5,1.1,0xffffff);
 for(const[px,py,sg] of [[ax,ay,1],[bx,by,-1]])for(let k=-22;k<=22;k+=6){if(!k)continue;const qx=px+sg*ux*15-uy*k,qy=py+sg*uy*15+ux*k;strip(qx,qy,qx+sg*ux*40,qy+sg*uy*40,2.5,1.1,0xffffff)}});
M.bd.forEach(p=>block(p,14));M.tm.forEach(p=>block(p,24,glass));
/* tower (position approximated) */
const TW=new T.Vector3(-560,82,0);
{const add=(g,c,y)=>{const m=new T.Mesh(g,mat(c));m.position.set(TW.x,y,TW.z);S.add(m)};
 add(new T.CylinderGeometry(5,8,70,16),0xe8e8e8,35);for(let y=12;y<70;y+=12)add(new T.CylinderGeometry(7.6-y*.037,7.6-y*.037,1,16),0x8a9096,y);
 add(new T.CylinderGeometry(11,6,6,12),0xbfc5cc,73);add(new T.CylinderGeometry(12,11,2,12),0x3d5a78,77);add(new T.CylinderGeometry(9,12,3,12),0xe8e8e8,92);add(new T.CylinderGeometry(.4,.4,16,6),0xcc2222,101)}
/* paint */
function label(text,w,h,fg,bg){return tex(256,128,x=>{if(bg){x.fillStyle=bg;x.fillRect(0,0,256,128)}x.fillStyle=fg;x.font='bold 90px sans-serif';x.textAlign='center';x.textBaseline='middle';x.fillText(text,128,68)})}
const lamps={};function lamp(c,x,y){(lamps[c]=lamps[c]||[]).push(x,1.8,-y)}
for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l,h=r.w/2;
 const at=(d,o)=>[ax+ux*d-uy*o,ay+uy*d+ux*o];
 for(const o of[-h+2,h-2])strip(...at(0,o),...at(l,o),1,1.2,0xffffff);
 for(const[n,d0,sg] of [[r.n1,0,1],[r.n2,l,-1]]){
  for(const o of[-10,10]){strip(...at(d0+sg*400,o),...at(d0+sg*450,o),9,1.2,0xffffff);for(const d of[150,300,600])strip(...at(d0+sg*d,o),...at(d0+sg*(d+22),o),4,1.2,0xffffff)}
  const m=new T.Mesh(new T.PlaneGeometry(36,22),new T.MeshBasicMaterial({map:label(n,0,0,'#fff'),transparent:true}));m.rotation.order='YXZ';m.rotation.x=-Math.PI/2;m.rotation.y=Math.atan2(uy*sg,ux*sg)-Math.PI/2;const q=at(d0+sg*90,0);m.position.set(q[0],1.4,-q[1]);S.add(m);
  for(let o=-h;o<=h;o+=4){lamp(0x22ff66,...at(d0,o));lamp(0xff3333,...at(d0-sg*4,o))}
  for(let d=30;d<=600;d+=30)for(const o of[-6,0,6])lamp(0xfff2cc,...at(d0-sg*d,o))}
 for(let d=0;d<=l;d+=60)for(const o of[-h-2,h+2])lamp(0xffffff,...at(d,o))}
M.tp.forEach((t,i)=>{if(i%3)return;const l=Math.hypot(t[2]-t[0],t[3]-t[1])||1,ox=-(t[3]-t[1])/l*13,oy=(t[2]-t[0])/l*13;lamp(0x2f6bff,t[0]+ox,t[1]+oy);lamp(0x2f6bff,t[0]-ox,t[1]-oy)});
const lampMats=Object.entries(lamps).map(([c,v])=>{const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(v,3));const m=new T.PointsMaterial({color:+c,size:2.4,sizeAttenuation:false,fog:false});S.add(new T.Points(g,m));return m});
M.lb.forEach(([n,x,y])=>{const m=new T.Sprite(new T.SpriteMaterial({map:label(n,0,0,'#ffd400','#111')}));m.scale.set(9,4.5,1);m.position.set(x+20,3,-y);S.add(m)});
/* aircraft: simple own low-poly model, nose along +x */
function plane(color){const g=new T.Group(),w=new T.MeshStandardMaterial({color:0xf4f6f8,roughness:.4,metalness:.2}),c=new T.MeshStandardMaterial({color,roughness:.4,metalness:.2}),dark=mat(0x23272c),
 add=(geo,m,x,y,z)=>{const o=new T.Mesh(geo,m);o.position.set(x,y,z);o.castShadow=true;g.add(o);return o};
 /* fuselage: lathe profile with painted window rows */
 const prof=[[0,-22],[.5,-20],[1.4,-15],[2.1,-9],[2.2,-4],[2.2,13],[2,16],[1.5,18.5],[.7,20.3],[0,21]].map(([r,y])=>new T.Vector2(r,y));
 const body=new T.CanvasTexture(windows());body.colorSpace=T.SRGBColorSpace;add(new T.LatheGeometry(prof,24).rotateZ(-Math.PI/2),new T.MeshStandardMaterial({map:body,roughness:.35,metalness:.2}),0,4,0);
 /* swept, tapered wings and tail */
 const slab=(pts,t,m,y)=>{const sh=new T.Shape();pts.forEach(([x,z],i)=>i?sh.lineTo(x,z):sh.moveTo(x,z));return add(new T.ExtrudeGeometry(sh,{depth:t,bevelEnabled:false}).rotateX(Math.PI/2),m,0,y,0)};
 slab([[5,0],[-5,-18],[-7.5,-18],[-4,0],[-7.5,18],[-5,18]],.5,w,3.4);slab([[-16,0],[-21,-7],[-23,-7],[-20,0],[-23,7],[-21,7]],.3,w,4.6);
 {const sh=new T.Shape();[[-14,5.5],[-21,14],[-23.5,14],[-20.5,5]].forEach(([x,y],i)=>i?sh.lineTo(x,y):sh.moveTo(x,y));add(new T.ExtrudeGeometry(sh,{depth:.5,bevelEnabled:false}),c,0,0,-.25)}
 for(const z of[-7,7]){add(new T.CylinderGeometry(1.35,1.15,5,16).rotateZ(-Math.PI/2),c,1.5,2,z);add(new T.CircleGeometry(1.2,16).rotateY(Math.PI/2),dark,4.05,2,z)}
 for(const[x,z] of[[13,0],[-3,-2.8],[-3,2.8]]){add(new T.BoxGeometry(.35,2.4,.35),dark,x,1.3,z);add(new T.CylinderGeometry(.75,.75,1.1,12).rotateX(Math.PI/2),dark,x,.75,z)}
 const b=add(new T.SphereGeometry(.6),new T.MeshBasicMaterial({color:0xff2222}),0,6.6,0);g.userData.beacon=b;
 for(const[col,x,z] of[[0xff0000,-6,-18],[0x00ff44,-6,18],[0xffffff,-22,0]])add(new T.SphereGeometry(.4),new T.MeshBasicMaterial({color:col}),x,3.6,z);
 g.scale.setScalar(1.4);S.add(g);return g}
let winCanvas;function windows(){if(winCanvas)return winCanvas;winCanvas=document.createElement('canvas');winCanvas.width=512;winCanvas.height=512;const x=winCanvas.getContext('2d');x.fillStyle='#f4f6f8';x.fillRect(0,0,512,512);
 x.fillStyle='#22344a';for(const u of[128,384])for(let v=110;v<400;v+=9)x.fillRect(u-5,v,10,4);x.fillRect(0,30,512,16);return winCanvas}
/* parked aircraft on some stands */
M.st.filter((s,i)=>i%4===0).forEach((s,i)=>{const g=plane([0x0a1f5c,0x8a1253,0x00a1e4,0xc8102e][i%4]);g.position.set(s[0],0,-s[1]);g.rotation.y=(90-s[3])*Math.PI/180;g.userData.beacon.visible=false;const br=new T.Group(),arm=new T.Mesh(new T.BoxGeometry(22,3,3.5),mat(0xb8bfc7)),leg=new T.Mesh(new T.BoxGeometry(1,4,3),mat(0x50565c));arm.position.set(36,5,-6);leg.position.set(30,2,-6);br.add(arm,leg);br.position.copy(g.position);br.rotation.y=g.rotation.y;S.add(br)});
/* atmosphere */
const puff=tex(128,128,x=>{const g=x.createRadialGradient(64,64,4,64,64,62);g.addColorStop(0,'rgba(255,255,255,.9)');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.fillRect(0,0,128,128)});
const cloudMat=new T.SpriteMaterial({map:puff,transparent:true,depthWrite:false,fog:false}),clouds=new T.Group();S.add(clouds);
for(let i=0;i<70;i++){const cx=(Math.random()-.5)*16000,cz=(Math.random()-.5)*16000,y=900+Math.random()*500;for(let k=0;k<5;k++){const c=new T.Sprite(cloudMat);c.position.set(cx+(Math.random()-.5)*700,y+Math.random()*80,cz+(Math.random()-.5)*500);c.scale.set(600,260,1);clouds.add(c)}}
const rainG=new T.BufferGeometry(),drops=[];for(let i=0;i<2500;i++){const x=(Math.random()-.5)*300,y=Math.random()*150,z=(Math.random()-.5)*300;drops.push(x,y,z,x,y-3,z)}
rainG.setAttribute('position',new T.Float32BufferAttribute(drops,3));const rain=new T.LineSegments(rainG,new T.LineBasicMaterial({color:0xaab8c8,transparent:true,opacity:.5}));S.add(rain);
function atmosphere(){const t=$('tod').value,w=$('wx').value,[bg,h,su,glow,ls]={day:[0x9cc4e8,1.6,1.4,0,.5],dusk:[0xe39a6b,.9,.7,.7,.9],night:[0x070b18,.28,.08,1,1]}[t];
 const c=new T.Color(bg);if(w!=='clear'&&w!=='cloudy')c.lerp(new T.Color(t==='night'?0x0d1118:0x9aa3ab),.75);else if(w==='cloudy')c.lerp(new T.Color(t==='night'?0x0d1118:0x9aa3ab),.45);
 S.background.copy(c);S.fog.color.copy(c);sky.material.uniforms.hor.value.copy(c);sky.material.uniforms.top.value.set({day:0x3d74bd,dusk:0x3b4a7a,night:0x01030a}[t]).lerp(c,w==='clear'?0:.8);[S.fog.near,S.fog.far]={clear:[3500,14000],cloudy:[2500,11000],rain:[800,6000],fog:[200,2600]}[w];
 hemi.intensity=h;sun.intensity=w==='clear'?su:su*.35;sun.color.set(t==='dusk'?0xffa25a:0xffffff);wall.emissiveIntensity=glass.emissiveIntensity=glow;
 lampMats.forEach(m=>{m.size=ls>.8?2.6:1.2});
 clouds.visible=w!=='fog';cloudMat.opacity=w==='clear'?.35:.85;cloudMat.color.set(t==='night'?0x222a3a:t==='dusk'?0xffc7a0:w==='rain'?0x8a929c:0xffffff);rain.visible=w==='rain'}
/* sky dome, field pattern, grain */
const sky=new T.Mesh(new T.SphereGeometry(20000,32,16),new T.ShaderMaterial({side:T.BackSide,depthWrite:false,uniforms:{top:{value:new T.Color()},hor:{value:new T.Color()}},
vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nvarying vec3 v;void main(){v=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);\n#include <logdepthbuf_vertex>\n}',
fragmentShader:'#include <logdepthbuf_pars_fragment>\nuniform vec3 top,hor;varying vec3 v;void main(){\n#include <logdepthbuf_fragment>\ngl_FragColor=vec4(mix(hor,top,pow(max(normalize(v).y,0.),.5)),1.);\n#include <colorspace_fragment>\n}'}));S.add(sky);
const grain=(base,v,rep)=>{const t=tex(256,256,x=>{x.fillStyle=base;x.fillRect(0,0,256,256);for(let i=0;i<9000;i++){x.fillStyle=`rgba(${Math.random()<.5?'0,0,0':'255,255,255'},${Math.random()*v})`;x.fillRect(Math.random()*256,Math.random()*256,3,3)}});t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(rep,rep);return t};
ground.material=new T.MeshLambertMaterial({map:grain('#5f7342',.18,500)});
const fields=['#7d8a4a','#98935a','#4e6b38','#8a7552','#6f8444'];
for(let i=0;i<700;i++){const x=(Math.random()-.5)*16000,y=(Math.random()-.5)*16000;if(Math.abs(x)<4200&&Math.abs(y)<2100)continue;const w=150+Math.random()*500,m=new T.Mesh(new T.PlaneGeometry(w,w*(.4+Math.random())).rotateX(-Math.PI/2),mat(new T.Color(fields[i%5])));m.position.set(x,-.6+i%7*.02,-y);m.rotation.y=.25;S.add(m)}
{const tree=new T.InstancedMesh(new T.IcosahedronGeometry(7,0),mat(0x34522a),6000),o=new T.Object3D();let n=0;for(let c=0;c<200;c++){const cx=(Math.random()-.5)*14000,cy=(Math.random()-.5)*14000;if(Math.abs(cx)<4200&&Math.abs(cy)<2100)continue;for(let k=0;k<30;k++){o.position.set(cx+(Math.random()-.5)*220,5,-cy+(Math.random()-.5)*160);o.scale.setScalar(.6+Math.random());o.updateMatrix();tree.setMatrixAt(n++,o.matrix)}}tree.count=n;S.add(tree)}
/* concrete texture on pavement; shadows */
function surface(base,joints,metres){const t=tex(512,512,x=>{x.fillStyle=base;x.fillRect(0,0,512,512);
 for(let i=0;i<70;i++){const cx=Math.random()*512,cy=Math.random()*512,r=15+Math.random()*60,g=x.createRadialGradient(cx,cy,0,cx,cy,r);g.addColorStop(0,`rgba(${Math.random()<.6?'0,0,0':'255,255,255'},.09)`);g.addColorStop(1,'rgba(0,0,0,0)');x.fillStyle=g;x.fillRect(cx-r,cy-r,2*r,2*r)}
 for(let i=0;i<26000;i++){x.fillStyle=`rgba(${Math.random()<.5?'0,0,0':'255,255,255'},${Math.random()*.2})`;x.fillRect(Math.random()*512,Math.random()*512,2,2)}
 if(joints){x.fillStyle='rgba(35,35,35,.4)';for(let i=0;i<512;i+=joints){x.fillRect(i,0,2,512);x.fillRect(0,i,512,2)}}});t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(1/metres,1/metres);return t}
const concrete=surface('#d9d6d0',64,60),asphalt=surface('#c8c8c8',0,40),turf=surface('#ffffff',0,90);
/* value noise -> normal map and roughness map */
function noiseMaps(){const N=256,h=new Float32Array(N*N);for(const[cell,amp] of[[32,.5],[8,.3],[2,.2]]){const g=N/cell,v=Array.from({length:g*g},Math.random);
 for(let y=0;y<N;y++)for(let x=0;x<N;x++){const fx=x/cell,fy=y/cell,ix=fx|0,iy=fy|0,tx=fx-ix,ty=fy-iy,at=(a,b)=>v[(b%g)*g+a%g];h[y*N+x]+=amp*((at(ix,iy)*(1-tx)+at(ix+1,iy)*tx)*(1-ty)+(at(ix,iy+1)*(1-tx)+at(ix+1,iy+1)*tx)*ty)}}
 const mk=f=>{const c=document.createElement('canvas');c.width=c.height=N;const x=c.getContext('2d'),d=x.createImageData(N,N);for(let y=0;y<N;y++)for(let k=0;k<N;k++){const[r,g,b]=f(k,y);d.data.set([r,g,b,255],(y*N+k)*4)}x.putImageData(d,0,0);const t=new T.CanvasTexture(c);t.wrapS=t.wrapT=T.RepeatWrapping;t.anisotropy=8;return t};
 const H=(x,y)=>h[((y+N)%N)*N+(x+N)%N];
 return{normal:mk((x,y)=>{const n=new T.Vector3((H(x-1,y)-H(x+1,y))*3,(H(x,y+1)-H(x,y-1))*3,1).normalize();return[n.x*127+128,n.y*127+128,n.z*127+128]}),rough:mk((x,y)=>{const v=120+H(x,y)*135;return[v,v,v]})}}
const NM=noiseMaps(),paved=[];
function pbr(o,map){const old=o.material,m=new T.MeshStandardMaterial({color:old.color,map,normalMap:NM.normal.clone(),roughnessMap:NM.rough,roughness:.95,metalness:0,envMapIntensity:.5});m.normalMap.repeat.copy(map.repeat);m.normalScale.set(.5,.5);o.material=m;paved.push(m)}
S.traverse(o=>{if(!o.isMesh||o===sky)return;const g=o.geometry,m=o.material,q=g.parameters;
 if(g.type==='ShapeGeometry')pbr(o,concrete);
 else if(g.type==='PlaneGeometry'&&m.isMeshLambertMaterial&&o!==ground){const c=m.color.getHex();
  if(c===0x6f747b||c===0x2c2f34){const uv=g.attributes.uv;for(let i=0;i<uv.count;i++)uv.setXY(i,uv.getX(i)*q.width,uv.getY(i)*q.height);pbr(o,asphalt)}
  else if(q.width>100&&q.height>50){turf.repeat.set(1/90,1/90);const t=turf.clone();t.repeat.set(q.width/90,q.height/90);m.map=t;m.needsUpdate=true}}
 o.receiveShadow=true;if(o.position.y>2||g.type==='ExtrudeGeometry')o.castShadow=true});
/* tyre marks in the touchdown zones */
{const rubber=tex(64,256,x=>{for(let i=0;i<260;i++){x.fillStyle=`rgba(10,10,10,${Math.random()*.22})`;x.fillRect(Math.random()<.5?14+Math.random()*10:40+Math.random()*10,Math.random()*256,2,20+Math.random()*70)}});
for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l;for(const d of[500,l-500]){const m=new T.Mesh(new T.PlaneGeometry(500,26).rotateX(-Math.PI/2),new T.MeshBasicMaterial({map:rubber.clone(),transparent:true,depthWrite:false}));const t=m.material.map;t.center.set(.5,.5);t.rotation=Math.PI/2;m.position.set(ax+ux*d,1.05,-(ay+uy*d));m.rotation.y=Math.atan2(uy,ux);S.add(m)}}}
/* runways in use: westbound 26R / 26L */
const RW={};for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(ax-bx,ay-by);RW[r.n2]={x:bx,y:by,ux:(ax-bx)/l,uy:(ay-by)/l,len:l,name:r.n2}}
const AIRLINES=[['DLH','Lufthansa',0x0a1f5c],['EWG','Eurowings',0x8a1253],['BAW','Speedbird',0x1b3c8c],['AUA','Austrian',0xc8102e],['SWR','Swiss',0xd52b1e],['KLM','KLM',0x00a1e4]];
let P=[],score=0,sel=null,track=false;
/* environment light from our own sky */
const pmrem=new T.PMREMGenerator(R);let envRT=null;
function environment(){const es=new T.Scene(),k=sky.clone();k.scale.setScalar(.004);es.add(k);envRT&&envRT.dispose();envRT=pmrem.fromScene(es,0,.1,200);S.environment=envRT.texture}
/* contact shadow under aircraft */
const blob=tex(128,128,x=>{const g=x.createRadialGradient(64,64,0,64,64,64);g.addColorStop(0,'rgba(0,0,0,.55)');g.addColorStop(1,'rgba(0,0,0,0)');x.fillStyle=g;x.fillRect(0,0,128,128)});
const blobMat=new T.MeshBasicMaterial({map:blob,transparent:true,depthWrite:false});
const addBlob=g=>{const m=new T.Mesh(new T.PlaneGeometry(40,30).rotateX(-Math.PI/2),blobMat);m.position.y=.9;g.add(m)};
S.children.filter(o=>o.isGroup&&o.userData.beacon).forEach(addBlob);
/* wet ground mirror for rain */
let mirror=null;if(HQ){mirror=new T.Reflector(new T.PlaneGeometry(9000,4200),{textureWidth:1024,textureHeight:576,shader:{name:'wet',uniforms:{color:{value:null},tDiffuse:{value:null},textureMatrix:{value:null},strength:{value:.35},time:{value:0}},
vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nuniform mat4 textureMatrix;varying vec4 vUv;varying vec3 wp;void main(){vUv=textureMatrix*vec4(position,1.);wp=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);\n#include <logdepthbuf_vertex>\n}',
fragmentShader:'#include <logdepthbuf_pars_fragment>\nuniform sampler2D tDiffuse;uniform float strength,time;varying vec4 vUv;varying vec3 wp;void main(){\n#include <logdepthbuf_fragment>\nvec4 u=vUv;u.xy+=vec2(sin(wp.x*.7+time*3.),cos(wp.z*.9+time*2.))*.0015*u.w;float patchy=.5+.5*sin(wp.x*.021)*sin(wp.z*.017+sin(wp.x*.008));gl_FragColor=vec4(texture2DProj(tDiffuse,u).rgb,strength*(.35+.65*patchy));}'}});
 mirror.rotation.x=-Math.PI/2;mirror.position.y=1.5;mirror.material.transparent=true;mirror.material.depthWrite=false;S.add(mirror)}
/* floodlight masts (instanced) with volumetric cones */
const masts=M.st.filter((v,i)=>i%9===0),pole=new T.InstancedMesh(new T.CylinderGeometry(.35,.6,28,8),mat(0x8d949b),masts.length),head=new T.InstancedMesh(new T.BoxGeometry(5,1,2),new T.MeshStandardMaterial({color:0x333333,emissive:0xfff0c8,emissiveIntensity:0}),masts.length),cones=new T.InstancedMesh(new T.ConeGeometry(22,28,24,1,true),new T.ShaderMaterial({transparent:true,depthWrite:false,blending:T.AdditiveBlending,side:T.DoubleSide,uniforms:{k:{value:0}},
vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nvarying float h;void main(){h=position.y/28.+.5;gl_Position=projectionMatrix*modelViewMatrix*instanceMatrix*vec4(position,1.);\n#include <logdepthbuf_vertex>\n}',
fragmentShader:'#include <logdepthbuf_pars_fragment>\nuniform float k;varying float h;void main(){\n#include <logdepthbuf_fragment>\ngl_FragColor=vec4(1.,.9,.65,k*h*h);}'}),masts.length);
{const o=new T.Object3D();masts.forEach((v,i)=>{const put=(mesh,y)=>{o.position.set(v[0]+24,y,-v[1]+14);o.updateMatrix();mesh.setMatrixAt(i,o.matrix)};put(pole,14);put(head,28.5);put(cones,14)});S.add(pole,head,cones)}
/* service vehicles (instanced) */
const spots=M.st.filter((v,i)=>i%2===0),cars=new T.InstancedMesh(new T.BoxGeometry(7,2.6,2.8),mat(0xffffff),spots.length),cabs=new T.InstancedMesh(new T.BoxGeometry(2,1.6,2.6),mat(0x223344),spots.length);
{const o=new T.Object3D(),c=new T.Color();spots.forEach((v,i)=>{o.position.set(v[0]-18+Math.random()*6,1.8,-v[1]+16+Math.random()*8);o.rotation.y=Math.random()*6.3;o.updateMatrix();cars.setMatrixAt(i,o.matrix);cars.setColorAt(i,c.set([0xf2c230,0xe8e8e8,0x2f6fd0,0xd8531f][i%4]));o.position.y=3.8;o.updateMatrix();cabs.setMatrixAt(i,o.matrix)});cars.castShadow=true;S.add(cars,cabs)}
/* particles: tyre smoke and wet spray */
const bits=[],bitMat=()=>new T.SpriteMaterial({map:puff,transparent:true,depthWrite:false});
for(let i=0;i<160;i++){const b=new T.Sprite(bitMat());b.visible=false;b.userData.t=0;S.add(b);bits.push(b)}
let bit=0;function emit(pos,color,size,life){const b=bits[bit++%bits.length];b.position.copy(pos);b.position.x+=(Math.random()-.5)*6;b.position.z+=(Math.random()-.5)*6;b.position.y=2+Math.random()*2;b.material.color.set(color);b.userData={t:life,life,size};b.visible=true}
function effects(dt){const wet=$('wx').value==='rain';for(const p of P){const ground=p.g.position.y<1;if(p.st==='rollout'&&p.v>55)emit(p.g.position,0xd8d8d8,9,1.6);if(wet&&ground&&p.v>25)emit(p.g.position,0xc8d4e0,14,1)}
 for(const b of bits){if(!b.visible)continue;const u=b.userData;u.t-=dt;if(u.t<=0){b.visible=false;continue}const k=1-u.t/u.life;b.scale.setScalar(u.size*(.5+1.5*k));b.material.opacity=.5*(1-k)}}
/* bloom + colour grade */
let composer=null,bloom=null,grade=null;if(HQ){const rt=new T.WebGLRenderTarget(innerWidth,innerHeight,{type:T.HalfFloatType,samples:4});composer=new T.EffectComposer(R,rt);composer.addPass(new T.RenderPass(S,cam));
 bloom=new T.UnrealBloomPass(new T.Vector2(innerWidth/2,innerHeight/2),.3,.4,.95);composer.addPass(bloom);composer.addPass(new T.OutputPass());
 grade=new T.ShaderPass({uniforms:{tDiffuse:{value:null},tint:{value:new T.Color(1,1,1)},sat:{value:1.1},con:{value:1.06}},vertexShader:'varying vec2 v;void main(){v=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
 fragmentShader:'uniform sampler2D tDiffuse;uniform vec3 tint;uniform float sat,con;varying vec2 v;void main(){vec3 c=texture2D(tDiffuse,v).rgb*tint;c=mix(vec3(dot(c,vec3(.299,.587,.114))),c,sat);c=(c-.5)*con+.5;vec2 d=v-.5;c*=1.-dot(d,d)*.45;gl_FragColor=vec4(c,1.);}'});composer.addPass(grade);
 onresize=()=>{size();composer.setSize(innerWidth,innerHeight)};onresize()}
function lighting(){const t=$('tod').value,w=$('wx').value,wet=w==='rain',dark=t==='night';environment();
 paved.forEach(m=>{m.roughness=wet?.35:.95;m.envMapIntensity=wet?1:.5});
 if(mirror){mirror.visible=wet;mirror.material.uniforms.strength.value=dark?.6:.4}
 head.material.emissiveIntensity=t==='day'?0:4;cones.visible=t!=='day';cones.material.uniforms.k.value=(dark?.16:.07)*(w==='clear'?1:1.8);
 if(bloom){bloom.strength=dark?.8:t==='dusk'?.45:.15;bloom.threshold=dark?.7:.95}
 if(grade){grade.uniforms.tint.value.set(...{day:[1.02,1,.98],dusk:[1.1,.98,.88],night:[.92,.97,1.12]}[t]);grade.uniforms.sat.value=w==='clear'||w==='cloudy'?1.12:.85}}
$('tod').onchange=$('wx').onchange=()=>{atmosphere();lighting()};atmosphere();lighting();
$('q').value=HQ?'high':'low';$('q').onchange=e=>{try{localStorage.setItem('t3d-q',e.target.value)}catch(x){}location.reload()};
const pts=n=>{score+=n;$('sc').textContent=score};
const DIG=['zero','one','two','three','four','five','six','seven','eight','niner'],say=s=>String(s).split('').map(c=>DIG[+c]).join(' ');
const rwSay=n=>say(n.slice(0,2))+(n[2]==='R'?' right':' left');
function log(who,msg){const d=document.createElement('div');d.textContent=who+': '+msg;$('log').append(d);$('log').scrollTop=1e9}
function radio(p,msg){log(p.cs,msg);if(window.speechSynthesis){const u=new SpeechSynthesisUtterance(msg+', '+p.tel+' '+say(p.num));u.lang='en-GB';u.rate=1.1;speechSynthesis.speak(u)}}
function pos(p,d,side,alt){const r=RW[p.rw];p.g.position.set(r.x+r.ux*d-r.uy*side,alt,-(r.y+r.uy*d+r.ux*side));p.g.rotation.y=Math.atan2(r.uy,r.ux)}
function spawn(dep){const a=AIRLINES[Math.random()*AIRLINES.length|0];let num;do num=String(100+Math.random()*900|0);while(P.some(p=>p.num===num));
 const rw=dep?'26L':'26R';if(dep&&P.some(p=>p.st==='hold'&&p.rw===rw))return;
 const p={tel:a[1],num,cs:a[0]+num,rw,dep,g:plane(a[2]),d:dep?40:-6000,v:dep?0:75,st:dep?'hold':'final',side:dep?(rw==='26L'?-90:90):0,clr:false,off:0};
 addBlob(p.g);P.push(p);radio(p,dep?`Tower, holding short runway ${rwSay(rw)}, ready for departure`:`Tower, on final runway ${rwSay(rw)}`);strips()}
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
 if(rain.visible){rain.position.set(TW.x,TW.y-80-(time*90)%3,TW.z)}clouds.position.x=(time*6)%2000-1000;
 step(dt);P.forEach(p=>p.g.userData.beacon.visible=time%1<.2);
 cam.position.copy(TW);cam.position.x+=Math.sin(yaw+Math.PI)*13;cam.position.z+=Math.cos(yaw+Math.PI)*13;if(track&&sel){cam.lookAt(sel.g.position)}else{cam.lookAt(cam.position.x+Math.cos(pitch)*Math.sin(yaw+Math.PI),cam.position.y+Math.sin(pitch),cam.position.z+Math.cos(pitch)*Math.cos(yaw+Math.PI))}
 effects(dt);if(mirror)mirror.material.uniforms.time.value=time;composer?composer.render():R.render(S,cam)});
window.dbg={P,step,spawn,parse,get score(){return score}};

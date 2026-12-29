/* 3D tower view Munich. Map: x east, y north (m) -> three (x, up, -y). All geometry and textures are generated in code. */
const T=THREE,$=id=>document.getElementById(id);
let HQ=true;try{HQ=localStorage.getItem('t3d-q')!=='low'}catch(e){}
const R=new T.WebGLRenderer({antialias:!HQ,logarithmicDepthBuffer:true,powerPreference:'high-performance'});let ratio=Math.min(devicePixelRatio,HQ?1.5:1);R.setPixelRatio(ratio);document.body.prepend(R.domElement);
R.shadowMap.enabled=true;R.shadowMap.type=T.PCFSoftShadowMap;R.toneMapping=T.ACESFilmicToneMapping;
const S=new T.Scene();S.fog=new T.Fog(0xffffff,500,16000);
const cam=new T.PerspectiveCamera(50,1,.5,40000);S.add(cam);
const size=()=>{R.setSize(innerWidth,innerHeight);cam.aspect=innerWidth/innerHeight;cam.updateProjectionMatrix()};onresize=size;size();
const hemi=new T.HemisphereLight(0xffffff,0x55663f,.2);S.add(hemi);
const sun=new T.DirectionalLight(0xffffff,3);sun.castShadow=true;sun.shadow.mapSize.setScalar(HQ?4096:2048);sun.shadow.bias=-.0003;S.add(sun,sun.target);
let seed=7;const rnd=()=>{seed=(seed*16807)%2147483647;return seed/2147483647};
const time={value:0};
/* ---------- shared noise ---------- */
const NOISE=`float h21(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){float a=.5,s=0.;for(int i=0;i<5;i++){s+=a*vn(p);p=mat2(1.6,1.2,-1.2,1.6)*p;a*=.5;}return s;}
`;
/* world-space detail so nothing tiles */
function detail(m,body){m.onBeforeCompile=s=>{s.vertexShader='varying vec3 vW;\n'+s.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvW=(modelMatrix*vec4(position,1.)).xyz;');
 s.fragmentShader='varying vec3 vW;\n'+NOISE+s.fragmentShader.replace('#include <map_fragment>','#include <map_fragment>\nfloat dist=length(vW-cameraPosition);float nearK=exp(-dist/350.);'+body)};m.customProgramCacheKey=()=>body;return m}
const std=(o)=>new T.MeshStandardMaterial(Object.assign({roughness:.85,metalness:0},o)),mat=c=>std({color:c});
const PAVE=`float st=fbm(vW.xz*.018)*.7+fbm(vW.xz*.11)*.3;diffuseColor.rgb*=.62+.72*st;
diffuseColor.rgb*=mix(1.,.72+.56*vn(vW.xz*3.1)*vn(vW.xz*11.),nearK);
float oil=smoothstep(.66,.8,fbm(vW.xz*.06+7.));diffuseColor.rgb*=1.-.35*oil;`;
const SLAB=PAVE+`vec2 sl=abs(fract(vW.xz/7.5)-.5);float jn=smoothstep(.487,.497,max(sl.x,sl.y));diffuseColor.rgb*=1.-.4*jn*exp(-dist/500.);diffuseColor.rgb*=.93+.14*h21(floor(vW.xz/7.5+.5));`;
const WORN=`float we=fbm(vW.xz*.5);diffuseColor.rgb*=.7+.45*we;`;
const paved=[],pave=(color,body)=>{const m=detail(std({color,roughness:.92}),body);paved.push(m);return m};
/* ---------- geometry batching ---------- */
const batches=new Map(),pavement=[];
function push(material,pos,nor,uv,col){let b=batches.get(material);if(!b)batches.set(material,b={p:[],n:[],u:[],c:[]});for(const v of pos)b.p.push(v);for(const v of nor)b.n.push(v);for(const v of uv)b.u.push(v);if(col)for(const v of col)b.c.push(v)}
function flush(){for(const[m,b] of batches){const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(b.p,3));g.setAttribute('normal',new T.Float32BufferAttribute(b.n,3));g.setAttribute('uv',new T.Float32BufferAttribute(b.u,2));if(b.c.length)g.setAttribute('color',new T.Float32BufferAttribute(b.c,3));const o=new T.Mesh(g,m);o.receiveShadow=true;o.castShadow=!!m.userData.cast;S.add(o)}batches.clear()}
const shape=pts=>{const s=new T.Shape();for(let i=0;i<pts.length;i+=2)i?s.lineTo(pts[i],pts[i+1]):s.moveTo(pts[i],pts[i+1]);return s};
function flat(pts,y,m,col){const g=new T.ShapeGeometry(shape(pts)).toNonIndexed(),a=g.attributes.position,p=[],n=[],u=[],c=[];for(let i=0;i<a.count;i++){const x=a.getX(i),z=a.getY(i);p.push(x,y,-z);n.push(0,1,0);u.push(x,z);if(col)c.push(...col)}push(m,p,n,u,col&&c);return p}
function strip(x1,y1,x2,y2,w,y,m){const l=Math.hypot(x2-x1,y2-y1)||1,ox=-(y2-y1)/l*w/2,oy=(x2-x1)/l*w/2,A=[x1-ox,y,-(y1-oy)],B=[x2-ox,y,-(y2-oy)],C=[x2+ox,y,-(y2+oy)],D=[x1+ox,y,-(y1+oy)],p=[...A,...B,...C,...A,...C,...D];push(m,p,[0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0],[0,0,l,0,l,w,0,0,l,w,0,w]);return p}
function tex(w,h,draw,srgb=true){const c=document.createElement('canvas');c.width=w;c.height=h;draw(c.getContext('2d'),w,h);const t=new T.CanvasTexture(c);if(srgb)t.colorSpace=T.SRGBColorSpace;t.anisotropy=8;t.wrapS=t.wrapT=T.RepeatWrapping;return t}
/* ---------- ground ---------- */
const ground=new T.Mesh(new T.PlaneGeometry(60000,60000).rotateX(-Math.PI/2),detail(std({color:0xffffff,roughness:1}),`
vec2 g=vW.xz;float big=fbm(g*.0016),mid=fbm(g*.012),fine=fbm(g*.16);
vec3 grass=mix(vec3(.075,.095,.034),vec3(.17,.165,.07),mid*.8+big*.35);grass=mix(grass,vec3(.20,.17,.095),smoothstep(.58,.8,fbm(g*.035+3.)));
float mow=smoothstep(-.3,.3,sin((g.y+g.x*.12)*.13));grass*=.94+.1*mow;
vec2 fg=mat2(.97,.24,-.24,.97)*g+60.*vec2(fbm(g*.002),fbm(g*.002+9.));vec2 cell=floor(fg/vec2(420.,260.));float id=h21(cell);
vec3 crop=id<.3?vec3(.10,.125,.045):id<.55?vec3(.19,.165,.085):id<.75?vec3(.13,.095,.06):vec3(.07,.10,.035);
crop*=.85+.3*fbm(g*.02);crop*=.95+.1*sin(fg.y*(.4+id));vec2 ed=abs(fract(fg/vec2(420.,260.))-.5);crop=mix(crop,vec3(.05,.065,.025),smoothstep(.485,.497,max(ed.x,ed.y)));
float outside=max(smoothstep(3300.,3700.,abs(g.x)),smoothstep(1900.,2150.,abs(g.y)));
diffuseColor.rgb=mix(grass,crop,outside)*(.72+.56*fine)*mix(1.,.5+.7*vn(g*vec2(7.,5.))+.5*vn(g*23.),nearK)*mix(1.,.7+.6*vn(g*1.1),nearK);`));
ground.position.y=-.12;ground.receiveShadow=true;S.add(ground);
/* ---------- pavement and paint ---------- */
const mSlab=pave(0x8f8d88,SLAB),mTaxi=pave(0x55575a,PAVE),mRun=pave(0x3c3e41,PAVE),mYel=detail(std({color:0xc79a1c}),WORN),mWhi=detail(std({color:0xd6d6d0}),WORN);
M.ap.forEach(p=>pavement.push(flat(p,0,mSlab)));
M.tp.forEach(t=>{pavement.push(strip(t[0],t[1],t[2],t[3],23,.04,mTaxi));strip(t[0],t[1],t[2],t[3],.45,.1,mYel)});
const lamps={};function lamp(c,x,y){(lamps[c]=lamps[c]||[]).push(x,.7,-y)}
const text=(s,fg,bg)=>tex(256,128,x=>{if(bg){x.fillStyle=bg;x.fillRect(0,0,256,128)}x.fillStyle=fg;x.font='bold 92px sans-serif';x.textAlign='center';x.textBaseline='middle';x.fillText(s,128,68)});
for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l,h=r.w/2,at=(d,o)=>[ax+ux*d-uy*o,ay+uy*d+ux*o];
 pavement.push(strip(ax,ay,bx,by,r.w,.08,mRun));
 for(let d=200;d<l-200;d+=60)strip(...at(d,0),...at(d+30,0),.9,.12,mWhi);
 for(const o of[-h+2,h-2])strip(...at(0,o),...at(l,o),.9,.12,mWhi);
 for(const[n,d0,sg] of[[r.n1,0,1],[r.n2,l,-1]]){
  for(let o=-24;o<=24;o+=3.6)if(Math.abs(o)>2)strip(...at(d0+sg*6,o),...at(d0+sg*36,o),1.8,.12,mWhi);
  for(const o of[-10,10]){strip(...at(d0+sg*400,o),...at(d0+sg*450,o),8,.12,mWhi);for(const d of[150,300,600])for(const k of[0,3])strip(...at(d0+sg*d,o+Math.sign(o)*k),...at(d0+sg*(d+22),o+Math.sign(o)*k),1.8,.12,mWhi)}
  const m=new T.Mesh(new T.PlaneGeometry(30,18),new T.MeshStandardMaterial({map:text(n,'#d8d8d2'),transparent:true,roughness:.9}));m.rotation.order='YXZ';m.rotation.x=-Math.PI/2;m.rotation.y=Math.atan2(uy*sg,ux*sg)-Math.PI/2;const q=at(d0+sg*70,0);m.position.set(q[0],.13,-q[1]);S.add(m);
  for(let o=-h;o<=h;o+=4){lamp(0x22ff66,...at(d0,o));lamp(0xff3333,...at(d0-sg*4,o))}
  for(let d=30;d<=750;d+=30)for(const o of(d===300?[-14,-10,-6,-2,2,6,10,14]:[-2,0,2]))lamp(0xfff0c4,...at(d0-sg*d,o))}
 for(let d=0;d<=l;d+=60)for(const o of[-h-2,h+2])lamp(0xfff6e0,...at(d,o));
 for(let d=0;d<=l;d+=30)lamp(0xfff6e0,...at(d,0))}
M.tp.forEach((t,i)=>{if(i%3)return;const l=Math.hypot(t[2]-t[0],t[3]-t[1])||1,ox=-(t[3]-t[1])/l*12.5,oy=(t[2]-t[0])/l*12.5;lamp(0x2f6bff,t[0]+ox,t[1]+oy);lamp(0x2f6bff,t[0]-ox,t[1]-oy)});
const dot=tex(64,64,x=>{const g=x.createRadialGradient(32,32,0,32,32,32);g.addColorStop(0,'#fff');g.addColorStop(.25,'rgba(255,255,255,.8)');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.fillRect(0,0,64,64)});
const lampMats=Object.entries(lamps).map(([c,v])=>{const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(v,3));const m=new T.PointsMaterial({color:+c,map:dot,size:4,sizeAttenuation:false,transparent:true,depthWrite:false,blending:T.AdditiveBlending,fog:false});m.userData.blue=+c===0x2f6bff;S.add(new T.Points(g,m));return m});
M.lb.filter(l=>/^[A-Z]{1,2}\d{0,2}$/.test(l[0])).forEach(([n,x,y])=>{const m=new T.Sprite(new T.SpriteMaterial({map:text(n,'#ffcf1a','#15161a')}));m.scale.set(3.4,1.7,1);m.position.set(x+18,1.4,-y);S.add(m)});
/* rubber in the touchdown zones */
{const rub=tex(64,256,x=>{for(let i=0;i<420;i++){x.fillStyle=`rgba(8,8,8,${rnd()*.16})`;x.fillRect(rnd()<.5?16+rnd()*10:38+rnd()*10,rnd()*256,1+rnd()*2,20+rnd()*90)}});rub.center.set(.5,.5);rub.rotation=Math.PI/2;
for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(bx-ax,by-ay),ux=(bx-ax)/l,uy=(by-ay)/l;for(const d of[480,l-480]){const m=new T.Mesh(new T.PlaneGeometry(620,30).rotateX(-Math.PI/2),std({map:rub,transparent:true,depthWrite:false}));m.position.set(ax+ux*d,.14,-(ay+uy*d));m.rotation.y=Math.atan2(uy,ux);S.add(m)}}}
/* ---------- buildings ---------- */
function facade(kind){const W=1024,H=512,lit=document.createElement('canvas');lit.width=W;lit.height=H;const L=lit.getContext('2d');L.fillStyle='#000';L.fillRect(0,0,W,H);
 const map=tex(W,H,x=>{const cols=kind==='glass'?32:24,rows=4,cw=W/cols,rh=H/rows;x.fillStyle=kind==='glass'?'#5d6669':'#c9c6bf';x.fillRect(0,0,W,H);
  if(kind!=='glass')for(let i=0;i<3500;i++){x.fillStyle=`rgba(0,0,0,${rnd()*.05})`;x.fillRect(rnd()*W,rnd()*H,2,6+rnd()*30)}
  for(let r=0;r<rows;r++){const on=rnd()<.75;for(let c=0;c<cols;c++){const pad=kind==='glass'?1.5:5,top=kind==='glass'?16:42,hh=kind==='glass'?rh-20:rh-78,v=(kind==='glass'?105:44)+rnd()*30;x.fillStyle=`rgb(${v*.8|0},${v|0},${v*1.12|0})`;x.fillRect(c*cw+pad,r*rh+top,cw-2*pad,hh);
   if(kind!=='glass'){x.fillStyle='rgba(0,0,0,.35)';x.fillRect(c*cw+pad,r*rh+top,cw-2*pad,5);if(rnd()<.3){x.fillStyle='rgba(215,212,200,.55)';x.fillRect(c*cw+pad,r*rh+top,cw-2*pad,hh*rnd())}}
   if(on?rnd()<.72:rnd()<.15){const b=.25+rnd()*.75;L.fillStyle=`rgb(${255*b|0},${(196+rnd()*30)*b|0},${(120+rnd()*50)*b|0})`;L.fillRect(c*cw+pad,r*rh+top,cw-2*pad,hh);if(kind==='glass'){L.fillStyle='rgba(0,0,0,.45)';L.fillRect(c*cw+pad,r*rh+top+hh*.6,cw-2*pad,hh*.4)}}}}});
 const em=new T.CanvasTexture(lit);em.colorSpace=T.SRGBColorSpace;em.wrapS=em.wrapT=T.RepeatWrapping;em.anisotropy=8;
 const rough=tex(W,H,x=>{x.fillStyle='rgb(0,215,0)';x.fillRect(0,0,W,H);const cols=kind==='glass'?32:24,cw=W/cols,rh=H/4;for(let r=0;r<4;r++)for(let c=0;c<cols;c++){x.fillStyle=`rgb(0,${18+rnd()*28|0},${kind==='glass'?235:200})`;x.fillRect(c*cw+(kind==='glass'?1.5:5),r*rh+(kind==='glass'?16:42),cw-(kind==='glass'?3:10),kind==='glass'?rh-20:rh-78)}},false);
 const m=new T.MeshStandardMaterial({map,emissiveMap:em,emissive:0xffffff,emissiveIntensity:0,roughnessMap:rough,metalnessMap:rough,roughness:1,metalness:1,vertexColors:true,side:T.DoubleSide});m.userData.cast=true;return m}
const wall=facade('wall'),glass=facade('glass');glass.color.set(0xbfd0d8).multiplyScalar(1.5);
const mRoof=detail(std({color:0xffffff,roughness:.95,vertexColors:true}),`float rf=fbm(vW.xz*.05);diffuseColor.rgb*=.7+.5*rf;vec2 rs=abs(fract(vW.xz/vec2(9.,30.))-.5);diffuseColor.rgb*=1.-.18*smoothstep(.485,.497,max(rs.x,rs.y));`);mRoof.userData.cast=true;
const inside=(x,y,p)=>{let c=false;for(let i=0,j=p.length-2;i<p.length;j=i,i+=2)if((p[i+1]>y)!==(p[j+1]>y)&&x<(p[j]-p[i])*(y-p[i+1])/(p[j+1]-p[i+1])+p[i])c=!c;return c};
const units=[];
function block(pts,h,face,tint){let area=0;const n=pts.length;for(let i=0;i<n;i+=2){const j=(i+2)%n;area+=pts[i]*pts[j+1]-pts[j]*pts[i+1]}const s=Math.sign(area)||1,fw=face===glass?48:40,fh=face===glass?20:14;let run=0;
 for(let i=0;i<n;i+=2){const j=(i+2)%n,x1=pts[i],y1=pts[i+1],x2=pts[j],y2=pts[j+1],l=Math.hypot(x2-x1,y2-y1);if(l<.05)continue;const nx=(y2-y1)/l*s,ny=-(x2-x1)/l*s;
  const quad=(a,b,v0,v1,c0,c1,m)=>{const A=[x1,a,-y1],B=[x2,a,-y2],C=[x2,b,-y2],D=[x1,b,-y1],u0=run/fw,u1=(run+l)/fw,nn=[nx,0,-ny],k=q=>tint.map(t=>t*q);push(m,s>0?[...A,...B,...C,...A,...C,...D]:[...B,...A,...D,...B,...D,...C],Array(6).fill(nn).flat(),s>0?[u0,v0,u1,v0,u1,v1,u0,v0,u1,v1,u0,v1]:[u1,v0,u0,v0,u0,v1,u1,v0,u0,v1,u1,v1],s>0?[...k(c0),...k(c0),...k(c1),...k(c0),...k(c1),...k(c1)]:[...k(c0),...k(c0),...k(c1),...k(c0),...k(c1),...k(c1)])};
  const m=Math.min(3.5,h*.3);quad(0,m,0,m/fh,.45,.95,face);quad(m,h,m/fh,h/fh,.95,1,face);quad(h,h+1.1,.001,.004,1,1,face);run+=l}
 flat(pts,h,mRoof,face===glass?[.46,.47,.48]:[.36,.355,.345]);
 let x0=1e9,x1=-1e9,y0=1e9,y1=-1e9;for(let i=0;i<n;i+=2){x0=Math.min(x0,pts[i]);x1=Math.max(x1,pts[i]);y0=Math.min(y0,pts[i+1]);y1=Math.max(y1,pts[i+1])}
 const want=Math.min(160,Math.abs(area)/2/260);for(let k=0;k<want*2.2;k++){const x=x0+rnd()*(x1-x0),y=y0+rnd()*(y1-y0);if([[0,0],[4,0],[-4,0],[0,4],[0,-4]].every(([a,b])=>inside(x+a,y+b,pts)))units.push([x,h,y,1.5+rnd()*4,.8+rnd()*2,1.5+rnd()*3])}}
const tints=[[.95,.94,.9],[.82,.83,.85],[.9,.84,.74],[.74,.76,.78],[1,1,1]];
M.bd.forEach((p,i)=>block(p,[8,11,14,17][i*7%4],wall,tints[i%5]));M.tm.forEach((p,i)=>block(p,[21,20,25,20,18,21][i%6],glass,[1,1,1]));
{const o=new T.Object3D(),u=new T.InstancedMesh(new T.BoxGeometry(1,1,1),std({color:0xffffff,roughness:.6,metalness:.3}),units.length),c=new T.Color();units.forEach(([x,h,y,a,b,d],i)=>{o.position.set(x,h+b/2,-y);o.rotation.y=.12;o.scale.set(a,b,d);o.updateMatrix();u.setMatrixAt(i,o.matrix);u.setColorAt(i,c.setScalar(.3+rnd()*.35))});u.castShadow=u.receiveShadow=true;S.add(u)}
flush();
/* ---------- tower (position approximated) and cab ---------- */
const TW=new T.Vector3(-560,82,0),cab=new T.Group(),inner=new T.Group();S.add(cab,inner);
{const con=detail(std({color:0xb9b6af}),PAVE),add=(g,m,y,p=cab)=>{const o=new T.Mesh(g,m);o.position.set(TW.x,y,TW.z);o.castShadow=true;p.add(o);return o};
 S.add(add(new T.CylinderGeometry(4.6,6.5,70,32),con,35));add(new T.CylinderGeometry(9.5,5,6,32),con,73);add(new T.CylinderGeometry(9.4,8.4,5,32,1,true),std({color:0x9fb2bd,metalness:.9,roughness:.08,side:T.DoubleSide}),82);add(new T.CylinderGeometry(9.8,9.8,1.4,32),con,78.6);add(new T.CylinderGeometry(9,10.4,1.6,32),con,86);add(new T.CylinderGeometry(.15,.3,14,8),mat(0xb02020),93);
 const dk=std({color:0x17191c,roughness:.6});for(let i=0;i<10;i++){const a=i/10*Math.PI*2+.31,p=new T.Mesh(new T.BoxGeometry(.05,5,.07),dk);p.position.set(TW.x+Math.cos(a)*5.2,TW.y+.5,TW.z+Math.sin(a)*5.2);p.rotation.y=-a;inner.add(p)}
 const sill=new T.Mesh(new T.TorusGeometry(5.2,.07,8,56).rotateX(Math.PI/2),dk);sill.position.set(TW.x,TW.y-2.5,TW.z);const lid=new T.Mesh(new T.TorusGeometry(5.2,.3,8,56).rotateX(Math.PI/2),dk);lid.position.set(TW.x,TW.y+2.9,TW.z);inner.add(sill,lid)}
/* ---------- aircraft: own generic twin-jet, nose along +x ---------- */
const PLANE=(()=>{
 const pr=[[-22,.05],[-21.4,.35],[-19,.95],[-16,1.5],[-13,1.85],[-10,2.06],[-7,2.12],[0,2.12],[8,2.12],[13,2.12],[15.5,2.04],[17.3,1.82],[18.8,1.42],[19.9,.95],[20.6,.5],[21,.03]];
 const body=new T.LatheGeometry(pr.map(([x,r])=>new T.Vector2(r,x)),36).rotateZ(-Math.PI/2),bp=body.attributes.position,bu=body.attributes.uv;
 for(let i=0;i<bp.count;i++){const x=bp.getX(i);bu.setY(i,(x+22)/43);bp.setY(i,bp.getY(i)*(x>-10?1.04:1)+4+(x<-8?Math.pow((-8-x)/14,1.6)*1.5:0)-(x>16?Math.pow((x-16)/5,2)*.45:0))}body.computeVertexNormals();
 /* wing: loft of aerofoil sections [span z, leading x, chord, thickness, height] */
 const foil=[[0,0],[.03,.45],[.12,.85],[.3,1],[.6,.68],[1,.04],[.6,-.3],[.3,-.5],[.1,-.45],[.02,-.2]];
 const loft=(secs,axis='z')=>{const N=foil.length,p=[],ix=[];secs.forEach(([s,x,c,t,h])=>foil.forEach(([a,b])=>axis==='z'?p.push(x-a*c,h+b*t,s):p.push(x-a*c,s,h+b*t)));for(let i=0;i<secs.length-1;i++)for(let k=0;k<N;k++){const a=i*N+k,b=i*N+(k+1)%N,c=a+N,d=b+N;ix.push(a,c,b,b,c,d)}const e=(secs.length-1)*N;for(let k=1;k<N-1;k++)ix.push(e,e+k+1,e+k);const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setIndex(ix);g.computeVertexNormals();return g};
 const both=f=>[f(1),f(-1)],white=[],tint=[],dark=[],metal=[];
 white.push(...both(s=>loft([[0,6.2,8.2,.55,2.9],[s*2.1,5.4,7.3,.5,2.95],[s*6.2,3,4.7,.34,3.2],[s*17,-3.6,1.6,.13,4.2]])),...both(s=>loft([[0,-15.6,3.9,.22,5.1],[s*6.3,-19.2,1.4,.09,5.5]])));
 tint.push(...both(s=>loft([[s*17,-3.6,1.6,.13,4.2],[s*17.6,-4.3,1.35,.1,4.75],[s*17.9,-5.4,.6,.05,6.3]])),loft([[5.4,-13.2,6.6,.22,0],[7,-15.2,4.9,.2,0],[12.4,-19.6,2.1,.1,0]],'y'));
 for(const z of[-5.8,5.8]){const nac=new T.LatheGeometry([[.95,2.4],[1.12,2.55],[1.25,2.35],[1.32,1.4],[1.25,-.2],[1,-1.6],[.92,-1.9]].map(a=>new T.Vector2(...a)),28).rotateZ(-Math.PI/2).translate(4.2,1.95,z);tint.push(nac);
  metal.push(new T.LatheGeometry([[.95,2.4],[1.12,2.56],[1.26,2.3]].map(a=>new T.Vector2(a[0]+.012,a[1])),28).rotateZ(-Math.PI/2).translate(4.2,1.95,z),new T.ConeGeometry(.6,1.8,20).rotateZ(Math.PI/2).translate(1.6,1.95,z));
  dark.push(new T.CircleGeometry(1,28).rotateY(Math.PI/2).translate(5.7,1.95,z),new T.CircleGeometry(.92,28).rotateY(-Math.PI/2).translate(2.4,1.95,z));white.push(loft([[3,5.6,4.6,.14,z],[3.5,4,3.6,.14,z]],'y'))}
 for(const[x,z] of[[14,-.28],[14,.28],[-1.6,-2.8],[-1.6,-3.5],[-1.6,2.8],[-1.6,3.5]]){const r=x>0?.42:.6;dark.push(new T.CylinderGeometry(r,r,.34,18).rotateX(Math.PI/2).translate(x,r,z))}
 for(const[x,z] of[[14,0],[-1.6,-3.15],[-1.6,3.15]])metal.push(new T.CylinderGeometry(.13,.16,2.2,10).translate(x,1.5,z));
 const join=list=>{const p=[],n=[];for(let g of list){g=g.index?g.toNonIndexed():g;p.push(...g.attributes.position.array);n.push(...g.attributes.normal.array)}const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setAttribute('normal',new T.Float32BufferAttribute(n,3));return g};
 return{body,white:join(white),tint:join(tint),dark:join(dark),metal:join(metal)}})();
const liveries={};function livery(c){if(liveries[c])return liveries[c];const css='#'+c.toString(16).padStart(6,'0');
 const map=tex(1024,2048,(x,W,H)=>{const Y=a=>(1-(a+22)/43)*H;x.fillStyle='#eceef0';x.fillRect(0,0,W,H);x.fillStyle='#a9aeb3';x.fillRect(W*.13,0,W*.24,H);
  x.fillStyle=css;x.beginPath();x.moveTo(0,H);x.lineTo(0,Y(-13));x.lineTo(W*.25,Y(-16));x.lineTo(W*.5,Y(-13));x.lineTo(W*.75,Y(-8));x.lineTo(W,Y(-13));x.lineTo(W,H);x.fill();
  x.strokeStyle='rgba(60,70,80,.16)';x.lineWidth=1.5;for(let a=-18;a<18;a+=2.6){x.beginPath();x.moveTo(0,Y(a));x.lineTo(W,Y(a));x.stroke()}
  for(const u of[.535,.965]){for(let a=-11.5;a<14;a+=.54){x.fillStyle='#1b232c';x.beginPath();x.ellipse(u*W,Y(a),13,7.5,0,0,7);x.fill()}for(const a of[-13,2.2,15]){x.strokeStyle='#7c848c';x.lineWidth=3;x.strokeRect(u*W-46,Y(a)-20,90,40)}}
  x.fillStyle='#10151b';for(let i=0;i<6;i++){const u=.59+i*.0545;x.beginPath();x.moveTo(u*W,Y(18.1));x.lineTo((u+.048)*W,Y(18.1));x.lineTo((u+.046)*W,Y(19));x.lineTo((u+.002)*W,Y(19));x.fill()}});
 return liveries[c]={body:std({map,roughness:.28,metalness:.1}),tint:std({color:c,roughness:.3,metalness:.15})}}
const mWing=std({color:0xc9ced2,roughness:.35,metalness:.35}),mTyre=std({color:0x0d0e10,roughness:.9,side:T.DoubleSide}),mMetal=std({color:0xb9bfc4,roughness:.25,metalness:.95});
const puff=tex(128,128,x=>{const g=x.createRadialGradient(64,64,4,64,64,62);g.addColorStop(0,'rgba(255,255,255,.8)');g.addColorStop(.5,'rgba(255,255,255,.3)');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.fillRect(0,0,128,128)});
const blob=new T.MeshBasicMaterial({map:tex(128,128,x=>{const g=x.createRadialGradient(64,64,0,64,64,64);g.addColorStop(0,'rgba(0,0,0,.6)');g.addColorStop(1,'rgba(0,0,0,0)');x.fillStyle=g;x.fillRect(0,0,128,128)}),transparent:true,depthWrite:false});
const glow=(c,s)=>{const o=new T.Sprite(new T.SpriteMaterial({map:dot,color:c,transparent:true,depthWrite:false,blending:T.AdditiveBlending}));o.scale.setScalar(s);return o};
const navs=[];function plane(color,big=rnd()<.25){const g=new T.Group(),L=livery(color);g.rotation.order='YZX';
 for(const[k,m] of[['body',L.body],['white',mWing],['tint',L.tint],['dark',mTyre],['metal',mMetal]]){const o=new T.Mesh(PLANE[k],m);o.castShadow=o.receiveShadow=true;g.add(o)}
 const sh=new T.Mesh(new T.PlaneGeometry(44,14).rotateX(-Math.PI/2),blob);sh.position.y=.18;g.add(sh);
 const b=glow(0xff2a1a,5);b.position.set(0,6.7,0);g.add(b);g.userData.beacon=b;
 for(const[c,x,y,z] of[[0xff2010,-3.8,4.4,-17.2],[0x10ff50,-3.8,4.4,17.2],[0xffffff,-22,5.6,0]]){const o=glow(c,1.6);o.position.set(x,y,z);o.userData.nav=true;navs.push(o);g.add(o)}
 const ll=glow(0xfff4d8,4);ll.position.set(14.5,1.8,0);ll.visible=false;g.add(ll);g.userData.land=ll;
 g.scale.setScalar(big?1.42:1);S.add(g);return g}
/* parked aircraft, jet bridges only where a terminal is in front */
const segD=(px,py,a,b,c,d)=>{const l=(c-a)**2+(d-b)**2||1,t=Math.max(0,Math.min(1,((px-a)*(c-a)+(py-b)*(d-b))/l));return Math.hypot(px-a-t*(c-a),py-b-t*(d-b))};
const nearTm=(x,y)=>{let m=1e9;for(const p of M.tm)for(let i=0;i<p.length;i+=2){const j=(i+2)%p.length;m=Math.min(m,segD(x,y,p[i],p[i+1],p[j],p[j+1]))}return m};
const parked=[],bridges=[];M.st.forEach((s,i)=>{const h=(90-s[3])*Math.PI/180,fx=s[0]+Math.cos(h)*36,fy=s[1]+Math.sin(h)*36,gate=nearTm(fx,fy)<28;if(gate)bridges.push([s,h]);
 if((gate?i%5<3:i%4===0)&&!parked.some(q=>Math.hypot(q.position.x-s[0],q.position.z+s[1])<48)){const g=plane([0x14305e,0x7a1f3d,0x0f6f86,0xa3262a,0x2f5d3a,0xc2701c][i%6],false);g.position.set(s[0],0,-s[1]);g.rotation.y=h;g.userData.beacon.visible=false;parked.push(g)}});
const inst=(geo,m,list,put)=>{const o=new T.Object3D(),q=new T.InstancedMesh(geo,m,Math.max(1,list.length));q.count=list.length;list.forEach((v,i)=>{o.position.set(0,0,0);o.rotation.set(0,0,0);o.scale.set(1,1,1);put(o,v,i,q);o.updateMatrix();q.setMatrixAt(i,o.matrix)});q.castShadow=q.receiveShadow=true;q.frustumCulled=false;S.add(q);return q};
const join=(list)=>{const p=[],n=[],c=[];for(let[g,col] of list){g=g.toNonIndexed();p.push(...g.attributes.position.array);n.push(...g.attributes.normal.array);for(let i=0;i<g.attributes.position.count;i++)c.push(...col)}const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setAttribute('normal',new T.Float32BufferAttribute(n,3));g.setAttribute('color',new T.Float32BufferAttribute(c,3));return g};
const box=(a,b,c,x,y,z)=>new T.BoxGeometry(a,b,c).translate(x,y,z),wheel=(x,z,r=.5)=>new T.CylinderGeometry(r,r,.35,12).rotateX(Math.PI/2).translate(x,r,z);
{const g=join([[new T.BoxGeometry(24,2.7,2.6).rotateY(.28).translate(26,4.9,-7.2),[.62,.64,.66]],[new T.BoxGeometry(24.1,1,2.7).rotateY(.28).translate(26,5.1,-7.2),[.1,.13,.16]],[box(3.4,3.2,3.6,14.2,4.8,-3.6),[.5,.52,.54]],[new T.CylinderGeometry(2.3,2.3,3.6,20).translate(38,5,-10.8),[.6,.62,.64]],[new T.CylinderGeometry(.6,.6,3.6,12).translate(38,1.8,-10.8),[.35,.36,.38]],[box(.5,3.6,2.4,20,1.8,-5.6),[.3,.31,.33]],[wheel(20,-4.4),[.05,.05,.05]],[wheel(20,-6.8),[.05,.05,.05]]]);
 inst(g,std({vertexColors:true,roughness:.5,metalness:.3}),bridges,(o,[s,h])=>{o.position.set(s[0],0,-s[1]);o.rotation.y=h})}
/* apron vehicles */
{const W=[.05,.05,.05],G=[.06,.08,.1],K=[1,1,1],D=[.4,.4,.4],m=()=>std({vertexColors:true,roughness:.45});
 const truck=join([[box(5,2.1,2.3,-.8,2,0),K],[box(1.9,1.5,2.2,2.9,1.5,0),K],[box(.1,.75,2,3.86,1.85,0),G],[box(1.2,.65,2.24,3,1.9,0),G],[box(7,.35,2,.2,.75,0),D],...[[2.7,1],[2.7,-1],[-2,1],[-2,-1]].map(([x,z])=>[wheel(x,z),W])]);
 const bus=join([[box(13,2.5,2.9,0,1.75,0),K],[box(12.6,1.1,2.96,0,2.05,0),G],[box(13.06,1.2,2.5,0,2.05,0),G],...[[4.6,1.3],[4.6,-1.3],[-4.4,1.3],[-4.4,-1.3]].map(([x,z])=>[wheel(x,z),W])]);
 const cart=join([[box(2.4,1,1.3,4,.9,0),K],[box(.7,.8,1.2,3.5,1.8,0),G],...[0,1,2].flatMap(i=>[[box(2.4,.15,1.4,1-i*3,.55,0),D],[box(1.9,.9,1.1,1-i*3,1.05,0),[.25+.15*i,.2,.3-.08*i]]]),...[4.7,3.3,1.7,.3,-1.3,-2.7,-4.3,-5.7].flatMap(x=>[[wheel(x,.6,.25),W],[wheel(x,-.6,.25),W]])]);
 const near=(list,geo,dx,dz,cols)=>{const c=new T.Color();const q=inst(geo,m(),list,(o,g,i,q)=>{const v=new T.Vector3(dx+(rnd()-.5)*5,0,dz+(rnd()-.5)*2).applyAxisAngle(new T.Vector3(0,1,0),g.rotation.y).add(g.position);o.position.copy(v);o.rotation.y=g.rotation.y+(rnd()-.5)*.9+(rnd()<.5?Math.PI:0);q.setColorAt(i,c.set(cols[i%cols.length]))});return q};
 near(parked,truck,2,14,[0xd9d9d6,0xd2a01c,0xe4e4e0,0x2a5a94]);near(parked.filter((v,i)=>i%3===0),bus,-6,-16,[0xe8e8e6,0xb9c4cc]);near(parked.filter((v,i)=>i%2===0),cart,4,-8,[0xd2a01c,0xc8c8c4]);
 inst(new T.ConeGeometry(.22,.7,10).translate(0,.35,0),std({color:0xe0561c}),parked.flatMap(g=>[[23,0],[0,19],[0,-19],[-24,0]].map(a=>[g,a])),(o,[g,a])=>{o.position.set(a[0],0,a[1]).applyAxisAngle(new T.Vector3(0,1,0),g.rotation.y).add(g.position)})}
/* ---------- floodlight masts, beams and light pools ---------- */
const masts=M.st.filter((v,i)=>i%6===0),mHead=std({color:0x222222,emissive:0xfff0d0,emissiveIntensity:0}),mPool=new T.MeshBasicMaterial({map:puff,color:0xffd9a0,transparent:true,depthWrite:false,blending:T.AdditiveBlending,opacity:0});
const mBeam=new T.ShaderMaterial({transparent:true,depthWrite:false,blending:T.AdditiveBlending,side:T.DoubleSide,uniforms:{k:{value:0}},vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nvarying float h;varying float e;void main(){h=position.y/26.;vec4 mv=modelViewMatrix*instanceMatrix*vec4(position,1.);vec3 n=normalize(normalMatrix*mat3(instanceMatrix)*normal);e=abs(dot(n,normalize(-mv.xyz)));gl_Position=projectionMatrix*mv;\n#include <logdepthbuf_vertex>\n}',fragmentShader:'#include <logdepthbuf_pars_fragment>\nuniform float k;varying float h;varying float e;void main(){\n#include <logdepthbuf_fragment>\ngl_FragColor=vec4(vec3(1.,.86,.62)*k*h*h*e*e,1.);}'});
{const put=(o,v)=>{const h=(90-v[3])*Math.PI/180;o.position.set(v[0]+Math.cos(h)*27-Math.sin(h)*21,0,-(v[1]+Math.sin(h)*27+Math.cos(h)*21))};
 inst(new T.CylinderGeometry(.18,.38,26,10).translate(0,13,0),std({color:0x8c9196,metalness:.6,roughness:.4}),masts,put);inst(new T.BoxGeometry(3.6,.7,1).translate(0,26,0),mHead,masts,put);
 const c=inst(new T.ConeGeometry(17,26,32,1,true).translate(0,13,0),mBeam,masts,put);c.castShadow=false;const p=inst(new T.PlaneGeometry(130,130).rotateX(-Math.PI/2).translate(0,.2,0),mPool,masts,put);p.castShadow=false}
/* ---------- trees, hills, Alps on the southern horizon ---------- */
{const g=new T.IcosahedronGeometry(1,HQ?2:1),p=g.attributes.position;for(let i=0;i<p.count;i++){const v=new T.Vector3().fromBufferAttribute(p,i),k=.78+.4*Math.abs(Math.sin(v.x*5.1+v.y*3.7)*Math.cos(v.z*4.6-v.y*2.2));p.setXYZ(i,v.x*k,v.y*k*1.25,v.z*k)}g.computeVertexNormals();
 const list=[];for(let c=0;c<(HQ?210:110);c++){const near=c%2===0,cx=(rnd()-.5)*(near?9500:17000),cy=near?(rnd()<.5?-1:1)*(2150+rnd()*900):(rnd()-.5)*15000;if(Math.abs(cx)<3700&&Math.abs(cy)<2100)continue;const an=rnd()*3,len=100+rnd()*420;for(let k=0;k<34;k++){const t=(rnd()-.5)*len,w=(rnd()-.5)*50;list.push([cx+Math.cos(an)*t-Math.sin(an)*w,cy+Math.sin(an)*t+Math.cos(an)*w])}}
 const col=new T.Color(),q=inst(g,std({color:0xffffff,roughness:1}),list,(o,v,i,q)=>{const s=4+rnd()*5;o.position.set(v[0],s*.9,-v[1]);o.rotation.y=rnd()*6;o.scale.set(s,s*(.9+rnd()*.5),s);q.setColorAt(i,col.setRGB(.035+rnd()*.04,.06+rnd()*.045,.02+rnd()*.015))});q.castShadow=false}
const ridge=(dist,hgt,a0,a1,f,s)=>{const p=[],N=700,H=[];const n1=x=>{const i=Math.floor(x),t=x-i,r=k=>{const q=Math.sin((k+s)*127.1)*43758.5453;return q-Math.floor(q)};return r(i)*(1-t)+r(i+1)*t};for(let i=0;i<=N;i++){const x=i*f;let h=0,a=1;for(let o=0;o<5;o++){h+=a*(1-Math.abs(n1(x*2**o+o*31)*2-1));a*=.5}H.push(hgt*h/1.94)}for(let i=0;i<N;i++){const A=a0+(a1-a0)*i/N,B=a0+(a1-a0)*(i+1)/N,ax=Math.cos(A)*dist,az=Math.sin(A)*dist,bx=Math.cos(B)*dist,bz=Math.sin(B)*dist;p.push(ax,-60,az,bx,-60,bz,bx,H[i+1],bz,ax,-60,az,bx,H[i+1],bz,ax,H[i],az)}const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));const m=new T.MeshBasicMaterial({fog:false,side:T.DoubleSide});S.add(new T.Mesh(g,m));return m};
const alps=ridge(18500,1150,.35,2.8,.09,3),hills=ridge(15500,170,0,Math.PI*2,.05,11);
/* ---------- sky ---------- */
const sunDir=new T.Vector3(),sky=new T.Mesh(new T.SphereGeometry(20000,48,24),new T.ShaderMaterial({side:T.BackSide,depthWrite:false,uniforms:{top:{value:new T.Color()},hor:{value:new T.Color()},gnd:{value:new T.Color()},sunC:{value:new T.Color()},cloC:{value:new T.Color()},shaC:{value:new T.Color()},sd:{value:sunDir},cover:{value:.5},stars:{value:0},time},
vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nvarying vec3 v;void main(){v=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);\n#include <logdepthbuf_vertex>\n}',
fragmentShader:'#include <common>\n#include <logdepthbuf_pars_fragment>\nuniform vec3 top,hor,gnd,sunC,cloC,shaC,sd;uniform float cover,stars,time;varying vec3 v;\n'+NOISE+`void main(){
#include <logdepthbuf_fragment>
vec3 d=normalize(v);float y=max(d.y,0.),mu=max(dot(d,sd),0.);vec3 c=mix(hor,top,1.-exp(-y*4.2));
c+=sunC*(.10*pow(mu,5.)*exp(-y*2.5)+.22*pow(mu,60.)+smoothstep(.99985,.99994,mu)*30.);
c+=stars*step(.9985,h21(floor(d.xz/(d.y+.4)*420.)))*smoothstep(.05,.4,d.y)*.8;
if(d.y>.004){vec2 p=d.xz/(d.y+.09)*1.15+time*.0016;float w=fbm(p*1.3+4.);float f=fbm(p*1.7+w*1.1);float e=mix(.74,.24,cover);float a=smoothstep(e,e+.2,f);
 float l=fbm((p+sd.xz*.14)*1.7+w*1.1);float lit=clamp(.55+(f-l)*3.2,0.,1.);vec3 cl=mix(shaC,cloC,lit)+sunC*.35*pow(mu,9.)*(1.-a*.6);
 c=mix(c,cl,a*smoothstep(.004,.13,d.y)*.94);}
if(d.y<0.)c=mix(hor,gnd,smoothstep(0.,-.06,d.y));
gl_FragColor=vec4(c,1.);
#include <tonemapping_fragment>
#include <colorspace_fragment>
}`}));sky.frustumCulled=false;S.add(sky);
/* ---------- rain and particles ---------- */
const rainG=new T.BufferGeometry(),drops=[];for(let i=0;i<5000;i++){const x=(rnd()-.5)*90,y=rnd()*60,z=(rnd()-.5)*90;drops.push(x,y,z,x+.12,y-1.3,z)}
rainG.setAttribute('position',new T.Float32BufferAttribute(drops,3));const rain=new T.LineSegments(rainG,new T.LineBasicMaterial({color:0xbfcbd6,transparent:true,opacity:.22,fog:false}));rain.frustumCulled=false;S.add(rain);
const bits=[];for(let i=0;i<200;i++){const b=new T.Sprite(new T.SpriteMaterial({map:puff,transparent:true,depthWrite:false}));b.visible=false;S.add(b);bits.push(b)}
let bit=0;function emit(pos,color,sz,life){const b=bits[bit++%bits.length];b.position.set(pos.x+(Math.random()-.5)*7,1+Math.random()*2,pos.z+(Math.random()-.5)*7);b.material.color.set(color);b.userData={t:life,life,size:sz};b.visible=true}
function effects(dt){const wet=$('wx').value==='rain';for(const p of P){const low=p.g.position.y<1;p.g.userData.land.visible=['final','takeoff','rollout','lined'].includes(p.st);if(p.st==='rollout'&&p.v>62)emit(p.g.position,0xcfcfcf,9,1.8);if(wet&&low&&p.v>25)emit(p.g.position,0xb9c6d2,15,1.1)}
 for(const b of bits){if(!b.visible)continue;const u=b.userData;u.t-=dt;if(u.t<=0){b.visible=false;continue}const k=1-u.t/u.life;b.scale.setScalar(u.size*(.5+1.7*k));b.material.opacity=.45*(1-k)}}
/* ---------- wet pavement mirror (exactly the paved area) ---------- */
let mirror=null;if(HQ){const p=[];for(const q of pavement)for(let i=0;i<q.length;i+=3)p.push(q[i],-q[i+2],0);const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(p,3));
 mirror=new T.Reflector(g,{textureWidth:1024,textureHeight:640,shader:{name:'wet',uniforms:{color:{value:null},tDiffuse:{value:null},textureMatrix:{value:null},strength:{value:.5},time},
 vertexShader:'#include <common>\n#include <logdepthbuf_pars_vertex>\nuniform mat4 textureMatrix;varying vec4 vUv;varying vec3 wp;void main(){vUv=textureMatrix*vec4(position,1.);wp=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);\n#include <logdepthbuf_vertex>\n}',
 fragmentShader:'#include <common>\n#include <logdepthbuf_pars_fragment>\nuniform sampler2D tDiffuse;uniform float strength,time;varying vec4 vUv;varying vec3 wp;\n'+NOISE+`void main(){
#include <logdepthbuf_fragment>
vec2 u=vUv.xy/vUv.w;float dist=length(wp-cameraPosition),puddle=smoothstep(.42,.6,fbm(wp.xz*.045)),amp=.012/(1.+dist*.01);u.x+=(vn(wp.xz*2.+time)-.5)*amp;
float sp=mix(.045,.008,puddle);vec3 c=vec3(0.);float ws=0.;for(int i=-4;i<=4;i++){float t=float(i)/4.,w=exp(-t*t*2.);c+=texture2D(tDiffuse,u+vec2((h21(gl_FragCoord.xy+float(i))-.5)*.004,t*sp)).rgb*w;ws+=w;}
float fr=.12+.88*pow(1.-abs(normalize(cameraPosition-wp).y),4.);gl_FragColor=vec4(c/ws,strength*fr*mix(.45,1.,puddle));
#include <tonemapping_fragment>
#include <colorspace_fragment>
}`}});mirror.rotation.x=-Math.PI/2;mirror.position.y=.11;Object.assign(mirror.material,{transparent:true,depthWrite:true,depthFunc:T.LessDepth});mirror.renderOrder=1;mirror.frustumCulled=false;S.add(mirror)}
/* ---------- post: bloom, tone, grade ---------- */
let composer=null,bloom=null,grade=null;if(HQ){composer=new T.EffectComposer(R,new T.WebGLRenderTarget(4,4,{type:T.HalfFloatType,samples:4}));composer.addPass(new T.RenderPass(S,cam));bloom=new T.UnrealBloomPass(new T.Vector2(innerWidth/2,innerHeight/2),.2,.6,1);composer.addPass(bloom);composer.addPass(new T.OutputPass());
 grade=new T.ShaderPass({uniforms:{tDiffuse:{value:null},sh:{value:new T.Color()},hi:{value:new T.Color()},sat:{value:1},time},vertexShader:'varying vec2 v;void main(){v=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
 fragmentShader:'uniform sampler2D tDiffuse;uniform vec3 sh,hi;uniform float sat,time;varying vec2 v;float h(vec2 p){return fract(sin(dot(p,vec2(12.98,78.23))+time)*43758.5);}void main(){vec3 c=texture2D(tDiffuse,v).rgb;float l=dot(c,vec3(.299,.587,.114));c=mix(vec3(l),c,sat);c*=mix(sh,hi,smoothstep(0.,.8,l));c=mix(c,c*c*(3.-2.*c),.35);vec2 d=v-.5;c*=1.-dot(d,d)*.55;c+=(h(v*900.)-.5)*.018;gl_FragColor=vec4(c,1.);}'});composer.addPass(grade);
 onresize=()=>{size();composer.setPixelRatio(ratio);composer.setSize(innerWidth,innerHeight)};onresize()}
/* ---------- time of day and weather ---------- */
const pmrem=new T.PMREMGenerator(R);let envRT=null;
const LOOK={day:{el:27,az:205,sun:[1,.93,.82],si:3.6,top:[.10,.25,.58],hor:[.62,.74,.88],clo:[1.25,1.2,1.14],sha:[.45,.5,.58],glow:0,exp:.92,sh:[.97,1,1.04],hi:[1.03,1,.96],env:1},
 dusk:{el:6,az:262,sun:[1,.52,.24],si:3.4,top:[.10,.17,.38],hor:[.95,.55,.34],clo:[1.35,.72,.45],sha:[.28,.24,.33],glow:.55,exp:.95,sh:[.97,.99,1.05],hi:[1.05,1,.93],env:1},
 night:{el:32,az:150,sun:[.45,.58,1],si:.22,top:[.004,.007,.018],hor:[.035,.036,.05],clo:[.03,.032,.042],sha:[.012,.013,.02],glow:.8,exp:1.3,sh:[.95,.99,1.12],hi:[1.05,1,.93],env:1}};
function atmosphere(){const t=$('tod').value,w=$('wx').value,L=LOOK[t],u=sky.material.uniforms,c=a=>new T.Color(...a),over={clear:0,cloudy:.45,rain:.88,fog:.92}[w];
 const el=L.el*Math.PI/180,az=L.az*Math.PI/180;sunDir.set(Math.sin(az)*Math.cos(el),Math.sin(el),-Math.cos(az)*Math.cos(el));
 const lum=t==='night'?.03:t==='dusk'?.3:.55,grey=new T.Color(lum*.95,lum,lum*1.06);
 u.top.value.copy(c(L.top)).lerp(grey,over);u.hor.value.copy(c(L.hor)).lerp(grey,over);u.gnd.value.copy(u.hor.value).multiply(new T.Color(.22,.24,.2));u.sunC.value.copy(c(L.sun)).multiplyScalar((t==='night'?.05:1.3)*(1-over));u.cloC.value.copy(c(L.clo)).lerp(grey,over);u.shaC.value.copy(c(L.sha)).lerp(grey.clone().multiplyScalar(.75),over);u.cover.value={clear:.42,cloudy:.72,rain:1,fog:1}[w];u.stars.value=t==='night'&&w==='clear'?1:0;
 sun.color.setRGB(...L.sun);sun.intensity=L.si*(1-over*.93);hemi.intensity=t==='night'?.12:.15;
 S.fog.color.copy(u.hor.value);[S.fog.near,S.fog.far]={clear:[900,21000],cloudy:[600,16000],rain:[100,6500],fog:[20,1500]}[w];
 for(const[m,k] of[[hills,.72],[alps,.82]]){m.color.copy(u.hor.value).lerp(new T.Color(.10,.15,.22).multiplyScalar(t==='night'?.1:1),1-(k+(1-k)*over))}
 wall.emissiveIntensity=L.glow*.8;glass.emissiveIntensity=L.glow;const dark=t!=='day'||w==='fog'||w==='rain';
 lampMats.forEach(m=>{m.size=(t==='night'?7:dark?5.5:2.5)*ratio;m.opacity=t==='night'?1:dark?.8:.35;m.visible=dark||!m.userData.blue});
 navs.forEach(o=>o.material.opacity=dark?.9:.3);mHead.emissiveIntensity=t==='night'?4:t==='dusk'?2.5:0;mPool.opacity={day:0,dusk:.1,night:.42}[t];mBeam.uniforms.k.value={day:0,dusk:.05,night:.12}[t]*(over>.8?2.2:1);
 rain.visible=w==='rain';rain.material.opacity=t==='night'?.1:.2;const wet=w==='rain';paved.forEach(m=>{m.roughness=wet?.38:.92;m.color.copy(m.userData.dry||(m.userData.dry=m.color.clone())).multiplyScalar(wet?.55:1)});
 if(mirror){mirror.visible=wet;mirror.material.uniforms.strength.value=.85}
 R.toneMappingExposure=L.exp;if(bloom){bloom.strength=t==='night'?.24:t==='dusk'?.28:.1;bloom.threshold=t==='night'?.8:1.05}
 if(grade){grade.uniforms.sh.value.setRGB(...L.sh);grade.uniforms.hi.value.setRGB(...L.hi);grade.uniforms.sat.value=over>.8?.88:1.04}
 const es=new T.Scene(),k=sky.clone();k.scale.setScalar(.004);es.add(k);envRT&&envRT.dispose();envRT=pmrem.fromScene(es,0,.1,200);S.environment=envRT.texture}
/* runways in use: westbound 26R / 26L */
const RW={};for(const r of M.rw){const[ax,ay]=r.a,[bx,by]=r.b,l=Math.hypot(ax-bx,ay-by);RW[r.n2]={x:bx,y:by,ux:(ax-bx)/l,uy:(ay-by)/l,len:l,name:r.n2}}
const AIRLINES=[['DLH','Lufthansa',0x0a1f5c],['EWG','Eurowings',0x8a1253],['BAW','Speedbird',0x1b3c8c],['AUA','Austrian',0xc8102e],['SWR','Swiss',0xd52b1e],['KLM','KLM',0x00a1e4]];
let P=[],score=0,sel=null,track=false;
const pts=n=>{score+=n;$('sc').textContent=score};
const DIG=['zero','one','two','three','four','five','six','seven','eight','niner'],say=s=>String(s).split('').map(c=>DIG[+c]).join(' ');
const rwSay=n=>say(n.slice(0,2))+(n[2]==='R'?' right':' left');
function log(who,msg){const d=document.createElement('div');d.textContent=who+': '+msg;$('log').append(d);$('log').scrollTop=1e9}
function radio(p,msg){log(p.cs,msg);if(window.speechSynthesis){const u=new SpeechSynthesisUtterance(msg+', '+p.tel+' '+say(p.num));u.lang='en-GB';u.rate=1.1;speechSynthesis.speak(u)}}
function pos(p,d,side,alt){const r=RW[p.rw];p.g.position.set(r.x+r.ux*d-r.uy*side,alt,-(r.y+r.uy*d+r.ux*side));p.g.rotation.y=Math.atan2(r.uy,r.ux);const want=alt>1?(p.st==='final'?.05:.17):0;p.g.rotation.z+=(want-p.g.rotation.z)*.06}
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

/* cameras */
let mode='tower',apron=0;const focus=new T.Vector3(),fwd=new T.Vector3();
const gates=parked.filter(g=>nearTm(g.position.x+Math.cos(g.rotation.y)*36,-g.position.z+Math.sin(g.rotation.y)*36)<28);
function shadows(){const e=mode==='tower'?1000:170;Object.assign(sun.shadow.camera,{left:-e,right:e,top:e,bottom:-e,near:10,far:6000});sun.shadow.normalBias=mode==='tower'?.8:.12;sun.shadow.camera.updateProjectionMatrix()}
const solid=[...M.tm,...M.bd],built=(x,y)=>solid.some(p=>inside(x,y,p));
const spot=new T.PointLight(0xffdcae,0,190,1.6);S.add(spot);
function setCam(m){mode=m;$('cam').value=m;track=false;inner.visible=m==='tower';cab.visible=m!=='tower';cam.fov=m==='tower'?50:42;cam.updateProjectionMatrix();if(m==='tower'){yaw=-Math.PI/2+.35;pitch=-.1}else if(m==='apron'){const g=gates[apron++%gates.length]||parked[0],h=g.rotation.y;pitch=-.07;
 /* first free viewing angle that is not blocked by a building */
 for(const a of[.75,-.75,1.15,-1.15,1.5,-1.5,1.9,-1.9,2.3,-2.3,2.7,3.14]){const x=Math.cos(h+a),z=-Math.sin(h+a);yaw=Math.atan2(-x,-z)-Math.PI;if([20,32,44,58,66].every(d=>[-.38,-.19,0,.19,.38].every(k=>!built(g.position.x+x*d-z*66*k*(d/66+.25),-(g.position.z+z*d+x*66*k*(d/66+.25))))))break}}else{yaw=-1.0;pitch=-.12}shadows()}
$('cam').onchange=e=>setCam(e.target.value);$('nextc').onclick=()=>setCam('apron');
function camera(){fwd.set(Math.cos(pitch)*Math.sin(yaw+Math.PI),Math.sin(pitch),Math.cos(pitch)*Math.cos(yaw+Math.PI));
 if(mode==='tower'){cam.position.copy(TW);if(track&&sel)cam.lookAt(sel.g.position);else cam.lookAt(focus.copy(TW).add(fwd));inner.visible=cam.fov>28;focus.set(-250,0,0)}
 else{const g=mode==='apron'?gates[(apron-1)%gates.length]||parked[0]:(sel||P.find(p=>p.st!=='hold')||P[0]||{g:parked[0]}).g;focus.copy(g.position);focus.y+=4;cam.position.copy(focus).addScaledVector(fwd,-(mode==='apron'?58:72));if(cam.position.y<27&&built(cam.position.x,-cam.position.z))cam.position.y=28;cam.position.y=Math.max(cam.position.y,2.2);cam.lookAt(focus)}
 spot.intensity=mode==='tower'?0:{day:0,dusk:250,night:800}[$('tod').value];spot.position.set(focus.x-fwd.x*30+14,24,focus.z-fwd.z*30+10);
 sun.target.position.copy(focus);sun.position.copy(focus).addScaledVector(sunDir,3000)}
$('tod').onchange=$('wx').onchange=atmosphere;atmosphere();setCam('tower');
$('q').value=HQ?'high':'low';$('q').onchange=e=>{try{localStorage.setItem('t3d-q',e.target.value)}catch(x){}location.reload()};
let last=performance.now(),tA=3,tD=12,slow=0,frames=0;
R.setAnimationLoop(now=>{const raw=(now-last)/1000,dt=Math.min(.1,raw);last=now;time.value+=dt;
 if((tA-=dt)<0){tA=70+Math.random()*40;if(P.length<6)spawn(false)}if((tD-=dt)<0){tD=60+Math.random()*40;if(P.length<6)spawn(true)}
 step(dt);P.forEach(p=>p.g.userData.beacon.visible=time.value%1<.12);effects(dt);camera();
 if(rain.visible)rain.position.set(cam.position.x,cam.position.y-28-(time.value*26)%8,cam.position.z);
 composer?composer.render():R.render(S,cam);
 /* keep it fluid: lower the resolution when the device cannot follow */
 if(++frames>60&&raw<1){slow+=raw;if(frames%60===0){if(slow/60>1/27&&ratio>.7&&!window.noAdapt){ratio*=.82;R.setPixelRatio(ratio);onresize()}slow=0}}});
window.dbg={P,step,spawn,parse,setCam,info:()=>R.info.render,get score(){return score}};

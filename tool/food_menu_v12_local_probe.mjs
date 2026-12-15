import {spawn} from 'node:child_process';
import {mkdir,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
const buildRoot=process.argv[2] ?? 'build/web';
const output = resolve(process.argv[3] ?? 'build/menu-evidence');
const port=Number(process.argv[4] ?? 8793);
const debugPort=port+589;
await mkdir(output,{recursive:true});
const server=spawn('C:/src/flutter/bin/cache/dart-sdk/bin/dart.exe',['tool/startup_performance_probe_server.dart',String(port),'menu-v12',buildRoot],{stdio:'inherit'});
const chrome=spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless=new','--remote-debugging-port='+debugPort,'--user-data-dir='+resolve(output,'profile'),'--no-first-run','about:blank'],{stdio:'ignore',windowsHide:true});
const pause=ms=>new Promise(r=>setTimeout(r,ms));
async function wait(fn,ms=45000){const end=Date.now()+ms;while(Date.now()<end){try{const r=await fn();if(r)return r}catch{}await pause(300)}throw Error('Timeout')}
let socket;
try {
const app=`http://127.0.0.1:${port}/or_app/`;
await wait(async()=>(await fetch(app)).ok);
const target=await wait(async()=>(await (await fetch(`http://127.0.0.1:${debugPort}/json/list`)).json()).find(x=>x.type==='page'));
socket=new WebSocket(target.webSocketDebuggerUrl);
await new Promise(r=>socket.addEventListener('open',r,{once:true}));
let id=0;const pending=new Map();
socket.addEventListener('message',e=>{const d=JSON.parse(e.data);pending.get(d.id)?.(d);pending.delete(d.id)});
const send=(method,params={})=>new Promise((yes,no)=>{const n=++id;pending.set(n,d=>d.error?no(d.error):yes(d.result));socket.send(JSON.stringify({id:n,method,params}))});
const evaluate=async expression=>(await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true})).result.value;
await send('Page.enable');
const seed = negative => `localStorage.setItem('flutter.or_app_device_settings_v1',JSON.stringify(JSON.stringify({presentationTheme:'baseCamp',reducedMotion:'on',baseCampLcdNegative:${negative}}))); localStorage.setItem('flutter.foodFacilityPresentation','true'); sessionStorage.setItem('or_app.initial_boot_presentation_claimed.v1','1');`;
let init = await send('Page.addScriptToEvaluateOnNewDocument',{source:seed(false)});
const tap = async (x,y) => {
  for(const type of ['mousePressed','mouseReleased'])
    await send('Input.dispatchMouseEvent',{type,x,y,button:'left',clickCount:1});
};
if(process.argv[5]==='perf'){
 await send('Emulation.setDeviceMetricsOverride',{width:320,height:568,deviceScaleFactor:1,mobile:false});
 const samples=[];
 for(let i=0;i<6;i++){
   await send('Page.navigate',{url:app+'?perf='+i+'#/food'});
   await wait(async()=>await evaluate(`location.search==='?perf=${i}' && (JSON.parse(localStorage.getItem('or_app.startup_diagnostic.v1')||'{}').events||[]).some(e=>e.event==='FIRST_FLUTTER_FRAME' && Date.parse(e.timestamp)>=performance.timeOrigin)`));
   const entry=await evaluate(`(()=>{const e=(JSON.parse(localStorage.getItem('or_app.startup_diagnostic.v1')||'{}').events||[]).find(e=>e.event==='FIRST_FLUTTER_FRAME' && Date.parse(e.timestamp)>=performance.timeOrigin);return Date.parse(e.timestamp)-performance.timeOrigin})()`);
   await pause(500);
   await evaluate(`window.framesDuringScroll=[]; requestAnimationFrame(function frame(t){framesDuringScroll.push(t);if(framesDuringScroll.length<24)requestAnimationFrame(frame)}); true`);
   await send('Input.synthesizeScrollGesture',{x:180,y:455,yDistance:-280,speed:550,gestureSourceType:'touch'});
   await wait(async()=>(await evaluate('framesDuringScroll.length'))===24);
   const gaps=await evaluate('framesDuringScroll.slice(1).map((t,i)=>t-framesDuringScroll[i])');
   if(i>0)samples.push({entry,gaps});
 }
 await writeFile(resolve(output,'performance.json'),JSON.stringify(samples,null,2));
 console.log(JSON.stringify(samples.map(s=>({entry:s.entry,maxFrameGap:Math.max(...s.gaps)}))));
}else{
for(const [width,height,negative] of [[390,844,false],[320,568,false],[320,844,false],[390,844,true]]){
 if(negative){
   await send('Page.removeScriptToEvaluateOnNewDocument',init);
   init=await send('Page.addScriptToEvaluateOnNewDocument',{source:seed(true)});
 }
 await send('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:false});
 await send('Page.navigate',{url:app+'?fixture='+width+'x'+height+'-'+negative+'#/food'});
 await pause(10000);
 const placeholder=await evaluate(`(()=>{const e=document.querySelector('flt-semantics-placeholder');if(e){const r=e.getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]}return null})()`);
 if(placeholder){const [x,y]=placeholder;for(const type of ['mousePressed','mouseReleased'])await send('Input.dispatchMouseEvent',{type,x,y,button:'left',clickCount:1});await pause(500);}
 const state=await evaluate(`({url:location.href,semantics:[...document.querySelectorAll('[aria-label]')].map(x=>x.getAttribute('aria-label')).slice(0,80)})`);
 console.log(width,height,JSON.stringify(state));
 const png=await send('Page.captureScreenshot',{format:'png'});
 await writeFile(resolve(output,`menu-${width}x${height}${negative?'-inv':''}.png`),Buffer.from(png.data,'base64'));
 if(height===568){
   await send('Input.dispatchMouseEvent',{type:'mouseWheel',x:160,y:420,deltaY:630,deltaX:0});
   await pause(450);
   const scrolled=await send('Page.captureScreenshot',{format:'png'});
   await writeFile(resolve(output,'menu-320x568-bottom.png'),Buffer.from(scrolled.data,'base64'));
 }
}
for(const [label,y] of [['food-entry',441],['record',503],['catalog',566],['sync',630],['coffee',694]]){
 await send('Page.navigate',{url:app+'?route='+label+'#/food'});
 await pause(5000);
 await tap(235,y);
 await pause(1500);
 const shot=await send('Page.captureScreenshot',{format:'png'});
 await writeFile(resolve(output,`route-${label}.png`),Buffer.from(shot.data,'base64'));
}
}
}finally{socket?.close();chrome.kill();server.kill()}

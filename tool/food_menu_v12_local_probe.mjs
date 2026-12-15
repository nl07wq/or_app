import {spawn} from 'node:child_process';
import {mkdir,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
const output = resolve('build/menu-evidence');
await mkdir(output,{recursive:true});
const server=spawn('C:/src/flutter/bin/cache/dart-sdk/bin/dart.exe',['tool/startup_performance_probe_server.dart','8793','menu-v12','build/web'],{stdio:'inherit'});
const chrome=spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless=new','--remote-debugging-port=9382','--user-data-dir='+resolve('build/menu-probe-profile'),'--no-first-run','about:blank'],{stdio:'ignore',windowsHide:true});
const pause=ms=>new Promise(r=>setTimeout(r,ms));
async function wait(fn,ms=45000){const end=Date.now()+ms;while(Date.now()<end){try{const r=await fn();if(r)return r}catch{}await pause(300)}throw Error('Timeout')}
let socket;
try {
const app='http://127.0.0.1:8793/or_app/';
await wait(async()=>(await fetch(app)).ok);
const target=await wait(async()=>(await (await fetch('http://127.0.0.1:9382/json/list')).json()).find(x=>x.type==='page'));
socket=new WebSocket(target.webSocketDebuggerUrl);
await new Promise(r=>socket.addEventListener('open',r,{once:true}));
let id=0;const pending=new Map();
socket.addEventListener('message',e=>{const d=JSON.parse(e.data);pending.get(d.id)?.(d);pending.delete(d.id)});
const send=(method,params={})=>new Promise((yes,no)=>{const n=++id;pending.set(n,d=>d.error?no(d.error):yes(d.result));socket.send(JSON.stringify({id:n,method,params}))});
const evaluate=async expression=>(await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true})).result.value;
await send('Page.enable');
await send('Page.addScriptToEvaluateOnNewDocument',{source:`localStorage.setItem('flutter.or_app_device_settings_v1',JSON.stringify(JSON.stringify({presentationTheme:'baseCamp',reducedMotion:'on'}))); localStorage.setItem('flutter.foodFacilityPresentation','true'); sessionStorage.setItem('or_app.initial_boot_presentation_claimed.v1','1');`});
for(const [width,height] of [[390,844],[320,568],[320,844]]){
 await send('Emulation.setDeviceMetricsOverride',{width,height,deviceScaleFactor:1,mobile:false});
 await send('Page.navigate',{url:app+'#/food'});
 await pause(10000);
 const placeholder=await evaluate(`(()=>{const e=document.querySelector('flt-semantics-placeholder');if(e){const r=e.getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]}return null})()`);
 if(placeholder){const [x,y]=placeholder;for(const type of ['mousePressed','mouseReleased'])await send('Input.dispatchMouseEvent',{type,x,y,button:'left',clickCount:1});await pause(500);}
 const state=await evaluate(`({url:location.href,semantics:[...document.querySelectorAll('[aria-label]')].map(x=>x.getAttribute('aria-label')).slice(0,80)})`);
 console.log(width,height,JSON.stringify(state));
 const png=await send('Page.captureScreenshot',{format:'png'});
 await writeFile(resolve(output,`menu-${width}x${height}.png`),Buffer.from(png.data,'base64'));
 if(height===568){
   await send('Input.dispatchMouseEvent',{type:'mouseWheel',x:160,y:420,deltaY:630,deltaX:0});
   await pause(450);
   const scrolled=await send('Page.captureScreenshot',{format:'png'});
   await writeFile(resolve(output,'menu-320x568-bottom.png'),Buffer.from(scrolled.data,'base64'));
 }
}
}finally{socket?.close();chrome.kill();server.kill()}

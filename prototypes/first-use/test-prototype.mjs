import {spawn} from 'node:child_process';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const directory=path.dirname(fileURLToPath(import.meta.url));
const profile=await fs.mkdtemp(path.join(os.tmpdir(),'undercurrent-H5-'));
const chrome=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',[
  '--headless=new','--no-first-run','--no-default-browser-check','--disable-background-networking',
  '--remote-debugging-port=0',`--user-data-dir=${profile}`,'--window-size=1500,1050','about:blank'
],{stdio:['ignore','ignore','pipe']});
let stderr='';chrome.stderr.on('data',data=>stderr+=data.toString());
let ws;const checks=[];const exceptions=[];
const pause=milliseconds=>new Promise(resolve=>setTimeout(resolve,milliseconds));
try{
  let port;
  for(let i=0;i<100;i++){
    try{port=Number((await fs.readFile(path.join(profile,'DevToolsActivePort'),'utf8')).split('\n')[0]);break;}catch{}
    if(chrome.exitCode!==null)throw new Error('Chrome stopped: '+stderr);
    await pause(50);
  }
  if(!port)throw new Error('Chrome did not expose its debugging port');
  const targets=await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  ws=new WebSocket(targets.find(target=>target.type==='page').webSocketDebuggerUrl);
  await new Promise((resolve,reject)=>{ws.addEventListener('open',resolve,{once:true});ws.addEventListener('error',reject,{once:true});});
  let identifier=0;const pending=new Map();
  ws.addEventListener('message',event=>{
    const message=JSON.parse(event.data);
    if(message.method==='Runtime.exceptionThrown')exceptions.push(message.params.exceptionDetails.exception?.description||message.params.exceptionDetails.text);
    if(message.id&&pending.has(message.id)){
      const {resolve,reject}=pending.get(message.id);pending.delete(message.id);
      message.error?reject(new Error(JSON.stringify(message.error))):resolve(message.result);
    }
  });
  const send=(method,params={})=>new Promise((resolve,reject)=>{const id=++identifier;pending.set(id,{resolve,reject});ws.send(JSON.stringify({id,method,params}));});
  const evaluate=async(expression,awaitPromise=false)=>{
    const result=await send('Runtime.evaluate',{expression,returnByValue:true,awaitPromise});
    if(result.exceptionDetails)throw new Error(result.exceptionDetails.exception?.description||result.exceptionDetails.text);
    return result.result.value;
  };
  const assert=async(name,expression)=>{
    const result=await evaluate(expression);
    if(!result)throw new Error(name+': '+JSON.stringify(await evaluate('window.__firstUse?.getState()')));
    checks.push(name);console.log('PASS:',name);
  };
  const click=async(selector)=>{await evaluate(`document.querySelector(${JSON.stringify(selector)}).click()`);await pause(65);};
  const pointerClick=async(selector,label)=>{
    const point=await evaluate(`(()=>{const node=Array.from(document.querySelectorAll(${JSON.stringify(selector)})).find(node=>node.textContent===${JSON.stringify(label)});const box=node.getBoundingClientRect();return {x:box.left+box.width/2,y:box.top+box.height/2};})()`);
    await send('Input.dispatchMouseEvent',{type:'mouseMoved',...point});
    await send('Input.dispatchMouseEvent',{type:'mousePressed',...point,button:'left',clickCount:1});
    await send('Input.dispatchMouseEvent',{type:'mouseReleased',...point,button:'left',clickCount:1});
    await pause(80);
  };
  const input=async(selector,value)=>{
    await evaluate(`(()=>{const node=document.querySelector(${JSON.stringify(selector)});Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(node,${JSON.stringify(value)});node.dispatchEvent(new Event('input',{bubbles:true}));})()`);
    await pause(65);
  };
  await send('Runtime.enable');await send('Page.enable');

  await send('Page.navigate',{url:process.env.PROTOTYPE_URL||'http://127.0.0.1:8766'});
  const ready=()=>evaluate(`new Promise((resolve,reject)=>{if(window.__firstUse){resolve(true);return;}const timeout=setTimeout(()=>reject(new Error('Prototype did not load')),20000);window.addEventListener('undercurrent:first-use-ready',()=>{clearTimeout(timeout);resolve(true);},{once:true});})`,true);
  await ready();
  const state='window.__firstUse.getState()';
  const pointer=async(selector)=>{
    const point=await evaluate(`(()=>{const box=document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect();return {x:box.left+box.width/2,y:box.top+box.height/2};})()`);
    await send('Input.dispatchMouseEvent',{type:'mouseMoved',...point});
    await send('Input.dispatchMouseEvent',{type:'mousePressed',...point,button:'left',clickCount:1});
    await send('Input.dispatchMouseEvent',{type:'mouseReleased',...point,button:'left',clickCount:1});
    await pause(80);
  };
  const screenshot=async(name)=>{const result=await send('Page.captureScreenshot',{format:'png'});await fs.writeFile(path.join(directory,name),Buffer.from(result.data,'base64'));};
  await click('#reset');
  await assert('First launch shows onboarding',`document.querySelector('[role="dialog"]').getAttribute('aria-label')==='首次使用说明'`);
  await assert('Menu and simulated shortcut disabled before acknowledgment',`document.querySelector('#toggle-screen').disabled&&document.querySelector('#simulate-hotkey').disabled`);
  await assert('Confirmation and enable blocked before practice',`document.querySelector('#acknowledge').disabled&&document.querySelector('#enable-blackout').disabled`);
  await assert('Restore instruction is red',`getComputedStyle(document.querySelector('#restore-warning')).color==='rgb(225, 59, 56)'`);
  await click('#toggle-screen');await click('#simulate-hotkey');
  await assert('Disabled actions cannot black out or increase count',`${state}.black===false&&${state}.blackoutCount===0`);
  await screenshot('preview-first-use.png');
  await click('#key-control');await click('#key-b');await click('#release-keys');
  await assert('Wrong combination stays locked and shows corrective hint',`!!document.querySelector('#practice-error')&&document.querySelector('#acknowledge').disabled&&${state}.blackoutCount===0`);
  await send('Input.dispatchKeyEvent',{type:'keyDown',key:'Escape',code:'Escape',windowsVirtualKeyCode:27});await pause(80);
  await assert('Escape cancels onboarding without enabling blackout',`!document.querySelector('[role="dialog"]')&&document.querySelector('#toggle-screen').disabled&&${state}.accepted===false`);
  await click('#open-guide');await click('.window-close');
  await assert('Window close preserves first-use restriction',`!document.querySelector('[role="dialog"]')&&document.querySelector('#simulate-hotkey').disabled`);
  await click('#open-guide');await click('#cancel-guide');
  await assert('Cancel preserves first-use restriction',`!document.querySelector('[role="dialog"]')&&document.querySelector('#toggle-screen').disabled`);
  await click('#wake-switch');
  await assert('Sleep control remains independent before acknowledgment',`${state}.awake&&${state}.accepted===false&&document.querySelector('#toggle-screen').disabled`);
  await click('#open-guide');
  await pointer('#key-control');await pointer('#key-option');await pointer('#key-q');await pointer('#release-keys');
  await assert('Correct simulated combination completes practice without blackout',`document.querySelector('#practice-status').textContent.includes('练习完成')&&${state}.black===false&&${state}.blackoutCount===0`);
  await assert('Practice enables acknowledgment but still requires consent',`!document.querySelector('#acknowledge').disabled&&document.querySelector('#enable-blackout').disabled&&${state}.accepted===false`);
  await pointer('#acknowledge');
  await assert('Acknowledgment enables final button',`!document.querySelector('#enable-blackout').disabled`);
  await pointer('#enable-blackout');
  await assert('Enable unlocks feature and closes guide without blacking out',`${state}.accepted&&!${state}.black&&${state}.blackoutCount===0&&!document.querySelector('[role="dialog"]')&&!document.querySelector('#toggle-screen').disabled`);
  await send('Page.reload');await pause(500);await ready();
  await assert('Acknowledgment and sleep settings persist after reload',`${state}.accepted&&${state}.awake&&!document.querySelector('[role="dialog"]')&&!document.querySelector('#toggle-screen').disabled`);
  await pointer('#toggle-screen');
  await assert('First blackout darkens both simulated screens and counts once',`${state}.black&&${state}.blackoutCount===1&&document.querySelectorAll('.monitor.black').length===2`);
  await click('#simulate-other-key');await click('#simulate-mouse');
  await assert('Other keys and mouse do not restore screens',`${state}.black&&${state}.blackoutCount===1`);
  await pointer('#simulate-hotkey');
  await assert('Same shortcut restores screens without changing count or sleep',`!${state}.black&&${state}.blackoutCount===1&&${state}.awake`);
  await click('#simulate-hotkey');
  await assert('Second blackout increments once more',`${state}.black&&${state}.blackoutCount===2`);
  await click('#simulate-hotkey');await click('#open-about');
  await assert('About shows current blackout count',`document.querySelector('#about-count').textContent==='2'`);
  await screenshot('preview-about.png');await click('.window-close');
  await click('#screen-help');
  await assert('Tooltip includes explicit red restore requirement',`document.querySelector('[role="tooltip"] .warning').textContent==='必须再次使用快捷键 ⌃⌥Q 才能恢复屏幕显示。'`);
  await click('#screen-help');
  await click('#reset');await click('#tweaks');
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('先练习快捷键')).querySelector('button').click()`);await pause(65);
  await assert('Checkbox-only variant removes practice and permits acknowledgment',`!document.querySelector('.practice')&&!document.querySelector('#acknowledge').disabled&&document.querySelector('#enable-blackout').disabled`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('深色外观')).querySelector('button').click()`);await pause(65);
  await assert('Dark appearance changes prototype',`document.querySelector('.prototype').classList.contains('dark')`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('紧凑菜单')).querySelector('button').click()`);await pause(65);
  await assert('Compact menu reduces row height',`document.querySelector('.prototype').classList.contains('compact')&&document.querySelector('#open-guide').getBoundingClientRect().height<35`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('先练习快捷键')).querySelector('button').click()`);await pause(65);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('深色外观')).querySelector('button').click()`);await pause(65);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('紧凑菜单')).querySelector('button').click()`);await pause(65);
  await evaluate(`window.postMessage({type:'miaoda:tweaks:deactivate'},'*')`);await pause(80);
  await click('#reset');
  await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});await pause(100);
  await assert('Narrow viewport has no horizontal overflow',`document.documentElement.scrollWidth<=window.innerWidth+1`);
  await screenshot('preview-mobile.png');
  if(exceptions.length)throw new Error('Browser exceptions: '+exceptions.join('\n'));
  await fs.writeFile(path.join(directory,'test-results.json'),JSON.stringify({passed:checks.length,checks,browserExceptions:exceptions},null,2));
  console.log(`Completed ${checks.length} browser checks.`);
}finally{
  ws?.close();chrome.kill('SIGTERM');
  await Promise.race([new Promise(resolve=>chrome.once('exit',resolve)),pause(2500)]);
  if(chrome.exitCode===null)chrome.kill('SIGKILL');
  await fs.rm(profile,{recursive:true,force:true});
}

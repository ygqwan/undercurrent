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
    if(!result)throw new Error(name+': '+JSON.stringify(await evaluate('window.__prototype?.getState()')));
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
  await send('Page.navigate',{url:process.env.PROTOTYPE_URL||'http://127.0.0.1:8765'});
  await evaluate(`new Promise((resolve,reject)=>{if(window.__prototype){resolve(true);return;}const timeout=setTimeout(()=>reject(new Error('Prototype runtime did not load')),20000);window.addEventListener('displaytoggle:ready',()=>{clearTimeout(timeout);resolve(true);},{once:true});})`,true);
  await click('#reset');
  await assert('flat first-level keeping-method entries',`!!document.querySelector('#open-hours')&&!document.querySelector('#method-group')`);
  await assert('stopped status hidden by default',`!document.querySelector('#live-status')&&!document.querySelector('.old-status')`);
  await assert('all keeping-method entries are disabled while stopped',`['#method-indefinite','#open-minutes','#open-hours','#method-apps'].every(selector=>document.querySelector(selector).disabled)`);
  await assert('stopped entries use the muted disabled style',`Number(getComputedStyle(document.querySelector('#open-hours')).opacity)<1`);
  await click('#method-indefinite');await click('#method-apps');await click('#open-hours');
  await assert('disabled clicks preserve the saved method and open no settings',`window.__prototype.getState().method.value===2&&!document.querySelector('[role="dialog"]')&&!document.querySelector('.submenu')`);
  const disabledRow=await evaluate(`(()=>{const box=document.querySelector('#open-minutes').getBoundingClientRect();return {x:box.left+box.width/2,y:box.top+box.height/2};})()`);
  await send('Input.dispatchMouseEvent',{type:'mouseMoved',...disabledRow});await pause(220);
  await assert('stopped hover does not open a submenu',`!document.querySelector('.submenu')`);
  await click('#wake-switch');
  await assert('master starts the saved condition and enables editing',`window.__prototype.getState().awake&&['#method-indefinite','#open-minutes','#open-hours','#method-apps'].every(selector=>!document.querySelector(selector).disabled)`);
  await click('#open-hours');await click('#hours-1');
  await assert('editing hours updates the running session',`window.__prototype.getState().awake&&window.__prototype.getState().method.value===1`);
  await assert('running status belongs to the section header',`document.querySelector('#live-status').parentElement.classList.contains('section-heading')`);
  await click('#wake-switch');
  await assert('manual stop disables editing and retains selection',`!window.__prototype.getState().awake&&window.__prototype.getState().method.value===1&&document.querySelector('#method-apps').disabled`);
  await click('#wake-switch');
  await assert('turning on restores editing',`window.__prototype.getState().awake&&!document.querySelector('#open-hours').disabled`);
  await click('#fast-forward');
  await assert('countdown changes without replacing original choice',`window.__prototype.getState().method.value===1&&document.querySelector('#open-hours').textContent.includes('1 小时')`);
  await click('#expire-now');
  await assert('expiration stops and retains condition',`!window.__prototype.getState().awake&&window.__prototype.getState().method.value===1`);
  await assert('expiration disables editing',`['#method-indefinite','#open-minutes','#open-hours','#method-apps'].every(selector=>document.querySelector(selector).disabled)`);
  await click('#wake-switch');await click('#open-hours');await click('#hours-2');
  await assert('keeping method can be changed after turning on again',`window.__prototype.getState().awake&&window.__prototype.getState().method.value===2`);
  await click('#wake-switch');
  await click('#toggle-screen');
  await assert('blackout does not start wake',`window.__prototype.getState().black&&!window.__prototype.getState().awake`);
  await click('#wake-switch');await click('#toggle-screen');
  await assert('restoring screens does not stop wake',`!window.__prototype.getState().black&&window.__prototype.getState().awake`);
  await click('#reset');await click('#wake-switch');await click('#method-apps');
  await input('#app-search','no-such-app');
  await assert('empty search retains selected apps',`document.querySelector('.empty-apps')&&document.querySelector('#app-summary').textContent.includes('已选 3 个')`);
  await input('#app-search','');await click('[data-filter="selected"]');
  await assert('selected-only filter preserves selections',`document.querySelectorAll('.app-row').length===3&&document.querySelectorAll('.app-row input:checked').length===3`);
  await click('#save-apps');
  await assert('saving app conditions updates the running session',`window.__prototype.getState().awake&&window.__prototype.getState().method.kind==='apps'`);
  await assert('any selected running app starts wake',`window.__prototype.getState().awake&&document.querySelector('#live-status').textContent.includes('2/3')`);
  await click('#running-trae');
  await assert('first selected app exit keeps wake',`window.__prototype.getState().awake&&document.querySelector('#live-status').textContent.includes('1/3')`);
  await assert('keeping-method entries remain editable while wake is active',`!document.querySelector('#method-apps').disabled&&!document.querySelector('#open-hours').disabled`);
  await click('#running-chrome');
  await assert('last selected app exit ends wake',`!window.__prototype.getState().awake`);
  await assert('last app exit disables keeping-method editing',`document.querySelector('#method-apps').disabled&&document.querySelector('#open-hours').disabled`);
  await click('#running-trae');
  await assert('reopening an app does not implicitly enable master',`!window.__prototype.getState().awake`);
  await click('#layout-tweaks');
  await assert('layout controls open',`!!document.querySelector('.twk-panel')`);
  await pointerClick('.twk-seg button','旧版下方');
  await assert('old status placement can be compared',`document.querySelector('.old-status')?.textContent==='已关闭'`);
  await pointerClick('.twk-seg button','标题右侧');
  await assert('recommended placement removes the separate status line',`!document.querySelector('.old-status')`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('配置入口放在一级')).querySelector('button').click()`);await pause(65);
  await assert('menu-depth comparison is interactive',`!!document.querySelector('#method-group')&&!document.querySelector('#open-hours')`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('配置入口放在一级')).querySelector('button').click()`);await pause(65);
  await evaluate(`window.postMessage({type:'miaoda:tweaks:deactivate'},'*')`);await pause(65);
  await click('#reset');await click('#wake-switch');await click('#open-minutes');await click('#custom-minutes');
  await input('#duration-input','0');await click('#save-duration');
  await assert('custom duration rejects zero',`!!document.querySelector('.form-error')`);
  await input('#duration-input','45');await click('#save-duration');
  await assert('custom duration updates the active session',`window.__prototype.getState().awake&&window.__prototype.getState().method.custom&&window.__prototype.getState().method.value===45`);
  await click('#open-minutes');
  await assert('custom selection does not mark an equal preset',`!!document.querySelector('#custom-minutes .tick')&&!document.querySelector('#minutes-45 .tick')`);
  await evaluate(`Array.from(document.querySelectorAll('#native-menu button')).find(node=>node.textContent==='设置黑屏快捷键…').click()`);await pause(65);
  await evaluate(`Array.from(document.querySelectorAll('.shortcut-modifiers button')).find(node=>node.textContent==='Shift').click()`);await pause(65);
  await evaluate(`(()=>{const select=document.querySelector('.shortcut-key select');select.value='B';select.dispatchEvent(new Event('change',{bubbles:true}));})()`);await pause(65);
  await click('.dialog-buttons .button.primary');
  await assert('shortcut help uses the edited display',`document.querySelector('.hover-help').textContent.includes('⌃⌥⇧B')&&window.__prototype.getState().shortcut.key==='B'`);
  await evaluate(`Array.from(document.querySelectorAll('#native-menu button')).find(node=>node.textContent.includes('关于 undercurrent')).click()`);await pause(65);
  await assert('About dialog opens',`document.querySelector('[role="dialog"]').getAttribute('aria-label')==='关于 undercurrent'`);
  await assert('About uses the configured GitHub repository',`document.querySelector('.about-link').getAttribute('href')==='https://github.com/ygqwan/undercurrent'`);
  await click('.dialog-buttons .button');
  await click('#layout-tweaks');
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('紧凑间距')).querySelector('button').click()`);await pause(65);
  await assert('compact spacing changes the menu',`document.querySelector('.prototype').classList.contains('compact')&&document.querySelector('#open-hours').getBoundingClientRect().height<40`);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('深色外观')).querySelector('button').click()`);await pause(65);
  await assert('dark appearance changes the app surface',`document.querySelector('.prototype').classList.contains('dark')`);
  await click('#method-apps');
  await assert('layout panel closes when a dialog opens',`!document.querySelector('.twk-panel')`);
  await click('#cancel-apps');
  await click('#layout-tweaks');
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('紧凑间距')).querySelector('button').click()`);await pause(65);
  await evaluate(`Array.from(document.querySelectorAll('.twk-row-h')).find(node=>node.textContent.includes('深色外观')).querySelector('button').click()`);await pause(65);
  await evaluate(`window.postMessage({type:'miaoda:tweaks:deactivate'},'*')`);await pause(65);
  await click('#reset');await click('#demo-timer');
  await assert('timer scenario enables simulated wake',`window.__prototype.getState().awake&&window.__prototype.getState().method.unit==='minutes'`);
  await send('Page.captureScreenshot',{format:'png'}).then(result=>fs.writeFile(path.join(directory,'preview.png'),Buffer.from(result.data,'base64')));
  const helpPoint=await evaluate(`(()=>{const box=document.querySelector('.help-button').getBoundingClientRect();return {x:box.left+box.width/2,y:box.top+box.height/2};})()`);
  await send('Input.dispatchMouseEvent',{type:'mouseMoved',...helpPoint});await pause(240);
  await send('Page.captureScreenshot',{format:'png'}).then(result=>fs.writeFile(path.join(directory,'preview-tooltip.png'),Buffer.from(result.data,'base64')));
  console.log('Layout:',await evaluate(`({tooltipAlign:getComputedStyle(document.querySelector('.hover-help')).textAlign,keepingIndent:document.querySelector('#method-indefinite .row-label').getBoundingClientRect().left-document.querySelector('.master-label').getBoundingClientRect().left})`));
  await send('Input.dispatchMouseEvent',{type:'mouseMoved',x:0,y:0});await pause(160);
  await send('Emulation.setDeviceMetricsOverride',{width:390,height:844,deviceScaleFactor:1,mobile:false});await pause(120);
  await assert('narrow layout has no horizontal overflow',`document.documentElement.scrollWidth<=window.innerWidth+1`);
  await send('Page.captureScreenshot',{format:'png'}).then(result=>fs.writeFile(path.join(directory,'preview-mobile.png'),Buffer.from(result.data,'base64')));
  if(exceptions.length)throw new Error('Browser exceptions: '+exceptions.join('\n'));
  await fs.writeFile(path.join(directory,'test-results.json'),JSON.stringify({passed:checks.length,checks,browserExceptions:exceptions},null,2));
  console.log(`Completed ${checks.length} browser checks.`);
}finally{
  ws?.close();chrome.kill('SIGTERM');
  await Promise.race([new Promise(resolve=>chrome.once('exit',resolve)),pause(2500)]);
  if(chrome.exitCode===null)chrome.kill('SIGKILL');
  await fs.rm(profile,{recursive:true,force:true});
}

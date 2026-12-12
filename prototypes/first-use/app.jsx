// Local prototype of first-use blackout onboarding. Match undercurrent's native
// menu; all keyboard actions below are simulated with pointer controls.
const {useState,useEffect,useRef}=React;
const TWEAK_DEFAULTS=/*EDITMODE-BEGIN*/{"practiceRequired":true,"dark":false,"compact":false}/*EDITMODE-END*/;
const STORAGE_KEY="undercurrent-first-use-prototype-v1";
const SHORTCUT="⌃⌥Q";
const INITIAL={accepted:false,black:false,blackoutCount:0,awake:false,startup:true,method:"无限期"};
function load(){try{return {...INITIAL,...JSON.parse(localStorage.getItem(STORAGE_KEY)||"{}")};}catch{return {...INITIAL};}}
function Icon({name,size=18}){
  const paths={help:<><circle cx="12" cy="12" r="9"></circle><path d="M9.5 9a2.5 2.5 0 0 1 5 0c0 2-2.5 2-2.5 4M12 17h.01"></path></>,check:<path d="m5 12 4 4L19 6"></path>,arrow:<path d="m9 5 7 7-7 7"></path>,screen:<><rect x="3" y="4" width="18" height="13" rx="2"></rect><path d="M8 21h8M12 17v4"></path></>,close:<path d="m6 6 12 12M6 18 18 6"></path>};
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name]}</svg>;
}
function Row({children,onClick,disabled=false,checked=false,arrow=false,id,indented=false}){
  return <button id={id} className={`menu-row ${indented?"indented":""}`} disabled={disabled} onClick={onClick}>
    {checked&&<span className="tick"><Icon name="check" size={14}/></span>}<span className="row-label">{children}</span>{arrow&&<Icon name="arrow" size={13}/>}
  </button>;
}
function Window({title,children,onClose}){
  return <section className="demo-window" role="dialog" aria-label={title}>
    <MacWindow width="100%" title={title}>{children}</MacWindow>
    <button className="window-close" aria-label="关闭窗口" onClick={onClose}><Icon name="close" size={12}/></button>
  </section>;
}
function App(){
  const [state,setState]=useState(load),[t,setTweak]=useTweaks(TWEAK_DEFAULTS);
  const [dialog,setDialog]=useState(()=>load().accepted?null:"onboarding");
  const [practiced,setPracticed]=useState(false),[confirmed,setConfirmed]=useState(false),[keys,setKeys]=useState([]),[practiceError,setPracticeError]=useState("");
  const [toast,setToast]=useState(""),[noticeId,setNoticeId]=useState(0),[help,setHelp]=useState(false),[menuOpen,setMenuOpen]=useState(true);
  const stateRef=useRef(state);stateRef.current=state;
  const notify=message=>{setToast(message);setNoticeId(n=>n+1);};
  const patch=changes=>setState(current=>({...current,...changes}));
  const openOnboarding=()=>{setPracticed(false);setConfirmed(false);setKeys([]);setPracticeError("");setHelp(false);setDialog("onboarding");};
  const dismiss=()=>{setDialog(null);setKeys([]);setPracticeError("");if(!state.accepted&&dialog==="onboarding")notify("尚未启用黑屏，可从菜单重新打开首次使用说明。");};
  useEffect(()=>{try{localStorage.setItem(STORAGE_KEY,JSON.stringify(state));}catch{}},[state]);
  useEffect(()=>{const timer=setTimeout(()=>setToast(""),4000);return()=>clearTimeout(timer);},[noticeId]);
  useEffect(()=>{const listener=event=>{if(event.key==="Escape"){event.preventDefault();dismiss();}};document.addEventListener("keydown",listener);return()=>document.removeEventListener("keydown",listener);},[dialog,state.accepted]);
  useEffect(()=>{window.__firstUse={getState:()=>stateRef.current};window.dispatchEvent(new Event("undercurrent:first-use-ready"));},[]);
  const reset=()=>{setState({...INITIAL});setMenuOpen(true);setPracticed(false);setConfirmed(false);setKeys([]);setPracticeError("");setHelp(false);setDialog("onboarding");setToast("");};
  const toggleBlack=()=>{
    if(!state.accepted){notify("请先完成首次使用说明。");return;}
    setState(current=>({...current,black:!current.black,blackoutCount:current.blackoutCount+(current.black?0:1)}));
    notify(state.black?"已模拟恢复屏幕显示。":"已模拟关闭所有屏幕，请点击“模拟快捷键”恢复。");
  };
  const releaseKeys=()=>{
    const correct=keys.length===3&&["Control","Option","Q"].every(key=>keys.includes(key));
    setKeys([]);
    if(correct){setPracticed(true);setPracticeError("");notify("快捷键练习完成，屏幕保持正常显示。");}
    else{setPracticeError("请点击 Control、Option 和 Q，再模拟释放按键。");}
  };
  const enable=()=>{
    if((t.practiceRequired&&!practiced)||!confirmed)return;
    patch({accepted:true});setDialog(null);setMenuOpen(true);notify("黑屏功能已启用；屏幕保持正常显示。");
  };
  const step=t.practiceRequired&&!practiced?1:!confirmed?2:3;
  return <div className={`prototype ${t.dark?"dark":""} ${t.compact?"compact":""}`} data-screen-label="undercurrent 首次黑屏交互原型">
    <header className="topbar"><div className="brand"><Icon name="screen"/>undercurrent<span>首次使用交互原型</span></div><div className="toolbar"><button id="reset" onClick={reset}>重置为首次安装</button><button id="tweaks" onClick={()=>window.postMessage({type:"miaoda:tweaks:activate"},"*")}>方案对比</button></div></header>
    <main className="workbench">
      <section className="menu-column"><div className="caption">菜单栏</div>{menuOpen?<MacGlass radius={17} dark={t.dark}><div className="menu-surface" id="native-menu">
        <div className="section-title">黑屏</div>
        <div className="screen-row"><button id="toggle-screen" className="screen-action" disabled={!state.accepted||state.black} onClick={toggleBlack}>{state.black&&<span className="screen-tick"><Icon name="check" size={14}/></span>}关闭所有屏幕</button><div className="help-target" onMouseEnter={()=>setHelp(true)} onMouseLeave={()=>setHelp(false)}><button id="screen-help" className="help-button" aria-label="屏幕操作说明" onClick={()=>setHelp(v=>!v)}><Icon name="help" size={16}/></button>{help&&<div className="tooltip" role="tooltip"><ul><li>作用：仅仅关闭显示器，不感知休眠、锁屏。</li><li>使用快捷键 {SHORTCUT} 将关闭所有屏幕。</li><li className="warning">必须再次使用快捷键 {SHORTCUT} 才能恢复屏幕显示。</li></ul></div>}</div><span className="shortcut">{SHORTCUT}</span></div>
        {!state.accepted&&<><div className="lock-hint">完成首次使用说明后可用</div><Row id="open-guide" onClick={openOnboarding}>首次使用说明…</Row></>}
        <Row id="shortcut-settings" onClick={()=>setDialog("shortcut")}>设置黑屏快捷键…</Row><div className="divider"></div>
        <div className="section-title"><span>休眠</span>{state.awake&&<span className="status-badge">{state.method}</span>}</div>
        <div className="master-row"><span>防止电脑自动休眠</span><button id="wake-switch" className={`switch ${state.awake?"on":""}`} role="switch" aria-checked={state.awake} aria-label="防休眠总开关" onClick={()=>patch({awake:!state.awake})}><i></i></button></div>
        <Row id="indefinite" indented disabled={!state.awake} checked={state.method==="无限期"} onClick={()=>patch({method:"无限期"})}>无限期</Row>
        <Row id="minutes" indented arrow disabled={!state.awake} onClick={()=>setDialog("minutes")}>分钟</Row>
        <Row id="hours" indented arrow disabled={!state.awake} onClick={()=>setDialog("hours")}>小时</Row>
        <Row id="apps" indented arrow disabled={!state.awake} onClick={()=>setDialog("apps")}>当 App 正在运行时…</Row><div className="divider"></div>
        <div className="section-title">系统</div><Row checked={state.startup} onClick={()=>patch({startup:!state.startup})}>开机自启动</Row><Row onClick={()=>{setMenuOpen(false);patch({black:false,awake:false});setDialog(null);notify("已模拟退出，点击“重新打开菜单”继续体验。");}}>退出</Row><Row id="open-about" onClick={()=>setDialog("about")}>关于 undercurrent…</Row>
      </div></MacGlass>:<button className="button" onClick={()=>setMenuOpen(true)}>重新打开菜单</button>}
      </section>
      <section className="experience-column">
        {dialog==="onboarding"&&<Window title="首次使用说明" onClose={dismiss}><div className="onboarding">
          <div className="progress" aria-label={`当前第 ${step} 步`}>{["练习恢复键","确认已知晓","启用功能"].map((label,index)=><span key={label} className={step===index+1?"current":step>index+1?"done":""}><b>{index+1}</b>{label}</span>)}</div>
          <h1>黑屏前，请记住恢复方式</h1><p className="warning" id="restore-warning">必须再次使用快捷键 {SHORTCUT} 才能恢复屏幕显示。</p>
          <div className="shortcut-display"><strong>{SHORTCUT}</strong><span>Control + Option + Q</span></div>
          <ul className="rules"><li>按其他按键或移动鼠标不会恢复显示。</li><li>黑屏仅控制显示器，与休眠和锁屏独立。</li></ul>
          {t.practiceRequired?<div className="practice"><div className="practice-title">先练习一次恢复快捷键</div><p>点击下方模拟键盘，再释放组合键。练习时屏幕不会变黑。</p><div className="keyboard">{["Command","Control","Option","Shift","Q","B"].map(key=><button key={key} id={`key-${key.toLowerCase()}`} aria-pressed={keys.includes(key)} disabled={practiced} className={`keycap ${keys.includes(key)?"pressed":""}`} onClick={()=>setKeys(current=>current.includes(key)?current.filter(k=>k!==key):[...current,key])}><strong>{{Command:"⌘",Control:"⌃",Option:"⌥",Shift:"⇧"}[key]||key}</strong>{key.length>1&&<span>{key}</span>}</button>)}</div><div className="practice-bottom"><div id="practice-status" className={`practice-status ${practiced?"success":""}`}>{practiced?<><Icon name="check" size={16}/>快捷键练习完成</>:"等待快捷键练习"}</div><button id="release-keys" className="button" disabled={!keys.length||practiced} onClick={releaseKeys}>模拟释放按键</button></div>{practiceError&&<div id="practice-error" className="form-error" role="alert">{practiceError}</div>}</div>:<p className="variant-note">当前对比方案：只阅读说明并勾选确认。</p>}
          <label className={`confirmation ${t.practiceRequired&&!practiced?"disabled":""}`}><input id="acknowledge" type="checkbox" checked={confirmed} disabled={t.practiceRequired&&!practiced} onChange={event=>setConfirmed(event.target.checked)}/><span>我已知道，黑屏后需再次使用此快捷键恢复。</span></label>
          <div className="dialog-footer"><span>启用功能后，屏幕仍保持正常显示。</span><div className="buttons"><button id="cancel-guide" className="button" onClick={dismiss}>暂不启用</button><button id="enable-blackout" className="button primary" disabled={(t.practiceRequired&&!practiced)||!confirmed} onClick={enable}>启用黑屏功能</button></div></div>
        </div></Window>}
        {dialog==="about"&&<Window title="关于 undercurrent" onClose={dismiss}><div className="about"><h1>undercurrent</h1><p className="muted">首次使用交互原型</p><p>独立控制所有显示器黑屏与电脑防休眠。</p><div className="about-stats"><strong>累计黑屏次数：<span id="about-count">{state.blackoutCount}</span> 次</strong><p>本原型内每次成功进入黑屏记 1 次，恢复显示不增加次数。</p><strong>防休眠：{state.awake?"开启":"关闭"}</strong></div><a href="https://github.com/ygqwan/undercurrent" target="_blank" rel="noreferrer">github.com/ygqwan/undercurrent</a><button className="button" onClick={dismiss}>关闭</button></div></Window>}
        {dialog==="shortcut"&&<Window title="设置黑屏快捷键" onClose={dismiss}><div className="simple-dialog"><h2>当前快捷键</h2><div className="shortcut-display"><strong>{SHORTCUT}</strong><span>Control + Option + Q</span></div><p>本原型固定使用此组合键，便于体验首次引导。原生应用支持自定义。</p><button className="button primary" onClick={dismiss}>返回菜单</button></div></Window>}
        {["minutes","hours","apps"].includes(dialog)&&<Window title="选择保持方式" onClose={dismiss}><div className="simple-dialog"><h2>{dialog==="apps"?"App 条件示例":"选择时长"}</h2><div className="choices">{(dialog==="apps"?["TraexPro","Google Chrome"]:dialog==="minutes"?["5 分钟","15 分钟","30 分钟"]:["1 小时","4 小时","8 小时"]).map(value=><button className="button" key={value} onClick={()=>{patch({method:dialog==="apps"?`${value}运行中`:value});setDialog(null);}}>{value}</button>)}</div><button className="button" onClick={dismiss}>取消</button></div></Window>}
        {!dialog&&<div className="completed" data-screen-label="首次引导结束"><Icon name={state.accepted?"check":"screen"} size={28}/><h1>{state.accepted?"黑屏功能已启用":"黑屏功能尚未启用"}</h1><p>{state.accepted?"现在可以在左侧关闭所有屏幕，再用下方模拟快捷键恢复。":"首次使用说明关闭后，黑屏菜单与快捷键仍不可用。"}</p><button className="button" id="reopen-guide" onClick={openOnboarding}>{state.accepted?"重看使用说明":"打开首次使用说明"}</button></div>}
        <div className="simulation"><div className="simulation-heading"><span>模拟显示器</span><span id="blackout-count">累计黑屏：{state.blackoutCount} 次</span></div><div className="monitors">{[1,2].map(index=><div key={index} className={`monitor ${state.black?"black":""}`}><span>屏幕 {index}</span><Icon name="screen" size={23}/><span>{state.black?"已黑屏":"正常显示"}</span></div>)}</div><div className="simulation-controls"><button id="simulate-hotkey" className="button" disabled={!state.accepted||dialog==="onboarding"} onClick={toggleBlack}>模拟快捷键 {SHORTCUT}</button><button id="simulate-other-key" className="button" onClick={()=>notify(state.black?"已模拟按其他键，屏幕继续保持黑屏。":"已模拟按其他键，屏幕状态保持不变。")}>模拟按其他键</button><button id="simulate-mouse" className="button" onClick={()=>notify(state.black?"已模拟移动鼠标，屏幕继续保持黑屏。":"已模拟移动鼠标，屏幕状态保持不变。")}>模拟移动鼠标</button></div><p className="prototype-note">本页只模拟交互。请点击模拟键盘和按钮体验，页面不控制真实屏幕或系统快捷键。</p></div>
      </section>
    </main>
    <TweaksPanel title="方案对比"><TweakSection label="首次确认方式"/><TweakToggle label="先练习快捷键（推荐）" value={t.practiceRequired} onChange={value=>{setTweak("practiceRequired",value);setPracticed(false);setConfirmed(false);setKeys([]);setPracticeError("");}}/><TweakSection label="显示"/><TweakToggle label="深色外观" value={t.dark} onChange={value=>setTweak("dark",value)}/><TweakToggle label="紧凑菜单" value={t.compact} onChange={value=>setTweak("compact",value)}/></TweaksPanel>
    {toast&&<div className="toast" role="status">{toast}</div>}
  </div>;
}
ReactDOM.createRoot(document.getElementById("root")).render(<App/>);

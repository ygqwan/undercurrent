/* Local interaction prototype. All apps, screens and timers are simulated.
   Design: hide redundant stopped status; show live status in the section header;
   promote keeping-method entries to the first menu level. */
const {useState, useEffect, useReducer, useRef} = React;
const APP_EXAMPLES = [
  {id:"traex", name:"TraexPro", short:"TX", running:true},
  {id:"trae", name:"TRAE", short:"TR", running:true},
  {id:"chrome", name:"Google Chrome", short:"CH", running:true},
  {id:"iterm", name:"iTerm", short:"IT", running:false},
  {id:"safari", name:"Safari", short:"SA", running:false},
  {id:"code", name:"Visual Studio Code", short:"VS", running:true}
];
const DEFAULT_METHOD = {kind:"duration", unit:"hours", value:2, seconds:7200, custom:false};
const initialState = () => ({awake:false, black:false, allowsAutoLock:false, method:{...DEFAULT_METHOD}, now:Date.now(), deadline:null,
  apps:APP_EXAMPLES.map(a=>({...a})), selectedApps:["trae","chrome","iterm"], startup:true,
  shortcut:{modifiers:["Control","Option"], key:"Q"}, usage:0, noticeId:0, message:""});
const methodLabel = method => method.kind === "indefinite" ? "无限期" : method.kind === "apps"
  ? `App（${method.ids.length} 个）` : `${method.value} ${method.unit === "hours" ? "小时" : "分钟"}`;
const runningTargets = state => state.method.kind === "apps" ? state.apps.filter(a=>state.method.ids.includes(a.id)&&a.running) : [];
const note = (state, message) => ({...state, noticeId:state.noticeId+1, message});
function reducer(state, action) {
  if(action.type === "RESET") return note(initialState(), "已恢复原型初始状态");
  if(action.type === "SET_AUTO_LOCK") {
    if(!state.awake)return state;
    return note({...state,allowsAutoLock:action.allowed},action.allowed?"防休眠期间允许系统自动锁屏":"防休眠期间同时抑制普通自动锁屏");
  }
  if(action.type === "TOGGLE_BLACK") return note({...state, black:!state.black}, state.black ? "已恢复页面中的屏幕显示" : "已关闭页面中的两个模拟屏幕");
  if(action.type === "TOGGLE_STARTUP") return note({...state, startup:!state.startup}, state.startup ? "已关闭模拟自启动" : "已开启模拟自启动");
  if(action.type === "SHORTCUT") return note({...state, shortcut:action.shortcut}, "已保存原型中的快捷键展示");
  if(action.type === "SET_METHOD") {
    let next = {...state, method:action.method, selectedApps:action.method.kind === "apps" ? action.method.ids : state.selectedApps};
    next.deadline = state.awake && action.method.kind === "duration" ? state.now + action.method.seconds*1000 : null;
    if(state.awake && action.method.kind === "apps" && !runningTargets(next).length) next.awake = false;
    return note(next, state.awake ? (next.awake ? `已更新保持方式：${methodLabel(action.method)}` : "所选 App 未运行，已停止防休眠并保存条件")
      : `已保存${methodLabel(action.method)}，打开总开关后执行`);
  }
  if(action.type === "TOGGLE_WAKE") {
    if(state.awake) return note({...state, awake:false, deadline:null}, "已停止防休眠，保持方式已保留");
    if(state.method.kind === "apps" && !runningTargets(state).length) return note(state, "所选 App 未运行，请先在右侧模拟打开一个 App");
    return note({...state, awake:true, deadline:state.method.kind === "duration" ? state.now+state.method.seconds*1000:null}, "已按当前保持方式开始防休眠");
  }
  if(action.type === "APP_RUNNING") {
    const next = {...state, apps:state.apps.map(a=>a.id===action.id ? {...a, running:!a.running} : a)};
    if(next.awake && next.method.kind === "apps" && !runningTargets(next).length) return note({...next, awake:false, deadline:null}, "所选 App 全部退出，防休眠已结束");
    return next;
  }
  if(action.type === "TICK") {
    const delta = Math.max(0, action.delta);
    const now = state.now + delta;
    const spent = state.awake ? (state.deadline === null ? delta : Math.min(delta, Math.max(0,state.deadline-state.now))) / 1000 : 0;
    const next = {...state, now, usage:state.usage+spent};
    if(state.awake && state.deadline !== null && now >= state.deadline) return note({...next, awake:false, deadline:null}, "会话已到期，总开关已关闭，保持方式已保留");
    return next;
  }
  return state;
}
function readInitial() {
  if(new URLSearchParams(location.search).get("preview")==="awake")return {...initialState(),awake:true,method:{kind:"indefinite"}};
  try {
    const saved = JSON.parse(localStorage.getItem("displaytoggle-flat-prototype"));
    if(saved && ["duration","apps","indefinite"].includes(saved.method?.kind) && Array.isArray(saved.apps)) return {...initialState(), ...saved, noticeId:0, message:""};
  } catch {}
  return initialState();
}
const clockText = seconds => {
  const n = Math.max(0, Math.ceil(seconds));
  return [Math.floor(n/3600),Math.floor(n/60)%60,n%60].map(v=>String(v).padStart(2,"0")).join(":");
};
const shortcutText = shortcut => ["Control","Option","Shift","Command"].filter(m=>shortcut.modifiers.includes(m))
  .map(m=>({Control:"⌃",Option:"⌥",Shift:"⇧",Command:"⌘"})[m]).join("")+shortcut.key;
function Icon({name, size=18}) {
  const paths = {
    brand:<>{(window.BRAND_MENU_PATHS||[]).map((shape,index)=><path key={index} d={shape.d} strokeWidth={shape.width} opacity={shape.opacity}></path>)}</>,
    display:<><rect x="3" y="4" width="18" height="13" rx="2"></rect><path d="M8 21h8M12 17v4"></path></>,
    check:<path d="m5 12 4 4L19 6"></path>,
    chevron:<path d="m9 5 7 7-7 7"></path>,
    search:<><circle cx="10.5" cy="10.5" r="6.5"></circle><path d="m16 16 4 4"></path></>,
    help:<><circle cx="12" cy="12" r="9"></circle><path d="M9.4 9a2.8 2.8 0 0 1 5.2 1.4c0 1.9-2.6 1.8-2.6 3.5M12 17h.01"></path></>,
    settings:<><path d="M4 7h16M4 17h16"></path><circle cx="9" cy="7" r="2" fill="currentColor"></circle><circle cx="15" cy="17" r="2" fill="currentColor"></circle></>,
    close:<path d="m6 6 12 12M18 6 6 18"></path>
  };
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.65" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name]||paths.display}</svg>;
}
function Switch({on,onClick,id,label,mini=false,disabled=false}) {
  return <button id={id} type="button" className={`switch ${on?"on":""} ${mini?"mini-switch":""}`} role="switch" aria-label={label} aria-checked={on} onClick={onClick} disabled={disabled}><span className="switch-thumb"></span></button>;
}
function Row({label,selected=false,value,arrow=false,onClick,disabled=false,id,open=false,children,onMouseEnter,onMouseLeave,indented=false}) {
  return <div className="submenu-host" onMouseEnter={disabled?undefined:onMouseEnter} onMouseLeave={onMouseLeave}>
    <button type="button" className={`menu-row ${open?"open":""} ${indented?"keeping-row":""}`} id={id} onClick={onClick} disabled={disabled}>
      {selected&&<span className="tick"><Icon name="check" size={14}/></span>}
      <span className="row-label">{label}</span>{value&&<span className="row-meta">{value}</span>}{arrow&&<Icon name="chevron" size={13}/>}
    </button>{!disabled&&children}
  </div>;
}
function Dialog({title,onClose,children}) {
  return <div className="dialog-overlay" onMouseDown={e=>{if(e.target===e.currentTarget)onClose();}}>
    <div className="dialog" role="dialog" aria-modal="true" aria-label={title}>
      <div className="dialog-bar"><div className="window-lights"><button aria-label="关闭窗口" onClick={onClose}></button><i></i><i></i></div><span className="dialog-bar-title">{title}</span><span style={{width:46}}></span></div>
      <div className="dialog-body">{children}</div>
    </div>
  </div>;
}
function AppPicker({state,onSave,onClose}) {
  const [selected,setSelected] = useState(state.selectedApps);
  const [query,setQuery] = useState("");
  const [filter,setFilter] = useState("all");
  const shown = state.apps.filter(a=>(filter!=="running"||a.running)&&(filter!=="selected"||selected.includes(a.id))&&a.name.toLowerCase().includes(query.trim().toLowerCase()));
  const countRunning = state.apps.filter(a=>selected.includes(a.id)&&a.running).length;
  const toggle = id => setSelected(ids=>ids.includes(id)?ids.filter(v=>v!==id):[...ids,id]);
  return <Dialog title="选择 App 条件" onClose={onClose}>
    <h2>选择 App 条件</h2><div className="dialog-summary" id="app-summary">已选 {selected.length} 个 · 当前 {countRunning} 个正在运行</div>
    <div className="search-box"><Icon name="search" size={16}/><input id="app-search" value={query} placeholder="搜索 App 名称…" autoFocus onChange={e=>setQuery(e.target.value)}/></div>
    <div className="filter-tabs">{[["running","正在运行"],["all","全部 App"],["selected",`只看已选（${selected.length}）`]].map(([key,label])=><button key={key} className={filter===key?"selected":""} data-filter={key} onClick={()=>setFilter(key)}>{label}</button>)}</div>
    <div className="app-list">{shown.length?shown.map(a=><label className="app-row" key={a.id}>
      <input type="checkbox" data-app={a.id} checked={selected.includes(a.id)} onChange={()=>toggle(a.id)}/><span className="app-icon">{a.short}</span><span className="app-row-name">{a.name}</span><span className={`running-label ${a.running?"":"not-running"}`}>{a.running?"运行中":"未运行"}</span>
    </label>):<div className="empty-apps">没有匹配的 App</div>}</div>
    <p className="dialog-rule">任意一个所选 App 运行时保持防休眠，全部退出后结束。<br/>保存后立即更新当前会话，黑屏始终独立控制。</p>
    <div className="dialog-buttons"><button className="button" id="cancel-apps" onClick={onClose}>取消</button><button className="button primary" id="save-apps" disabled={!selected.length} onClick={()=>onSave(selected)}>保存条件</button></div>
  </Dialog>;
}
function DurationDialog({unit,onSave,onClose}) {
  const [value,setValue] = useState("30");
  const [error,setError] = useState("");
  const title = unit === "hours" ? "小时":"分钟";
  const save = () => {
    const n = Number(value), maximum = unit === "hours" ? 8760:525600;
    if(!Number.isInteger(n)||n<=0||n>maximum){setError(`请输入 1–${maximum} 之间的整数`);return;}
    onSave({kind:"duration",unit,value:n,seconds:n*(unit==="hours"?3600:60),custom:true});
  };
  return <Dialog title={`自定义${title}`} onClose={onClose}><h2>自定义{title}</h2><div className="about-body">保存后立即更新当前防休眠会话。</div><div className="custom-form"><input id="duration-input" type="number" value={value} min="1" onChange={e=>{setValue(e.target.value);setError("");}} autoFocus/><span>{title}</span></div>{error&&<div className="form-error">{error}</div>}<div className="dialog-buttons"><button className="button" onClick={onClose}>取消</button><button className="button primary" id="save-duration" onClick={save}>保存</button></div></Dialog>;
}
function ShortcutDialog({shortcut,onSave,onClose}) {
  const [modifiers,setModifiers] = useState(shortcut.modifiers), [key,setKey] = useState(shortcut.key);
  return <Dialog title="设置黑屏快捷键" onClose={onClose}><h2>设置黑屏快捷键</h2><div className="about-body">此处只调整原型里的快捷键展示。请用点击体验屏幕开关。</div><div className="shortcut-modifiers">{["Control","Option","Shift","Command"].map(m=><button className={modifiers.includes(m)?"selected":""} key={m} onClick={()=>setModifiers(modifiers.includes(m)?modifiers.filter(x=>x!==m):[...modifiers,m])}>{m}</button>)}</div><div className="shortcut-key"><span>按键</span><select value={key} onChange={e=>setKey(e.target.value)}>{["Q","B","D","K","S","F1","F2"].map(k=><option key={k} value={k}>{k}</option>)}</select><strong>{shortcutText({modifiers,key})}</strong></div><div className="dialog-rule">至少选择 Control、Option 或 Command 中的一个。</div><div className="dialog-buttons"><button className="button" onClick={onClose}>取消</button><button className="button primary" disabled={!modifiers.some(m=>m!=="Shift")} onClick={()=>onSave({modifiers,key})}>保存</button></div></Dialog>;
}
function App() {
  const [state,dispatch] = useReducer(reducer,undefined,readInitial);
  const [t,setTweak] = useTweaks(window.TWEAK_DEFAULTS);
  const [submenu,setSubmenu] = useState(null), [dialog,setDialog] = useState(null), [menuOpen,setMenuOpen] = useState(true), [speed,setSpeed] = useState(1), [toast,setToast] = useState("");
  const stateRef = useRef(state), closeTimer = useRef(null);
  stateRef.current = state;
  useEffect(()=>{const timer=setInterval(()=>dispatch({type:"TICK",delta:250*speed}),250);return()=>clearInterval(timer);},[speed]);
  useEffect(()=>{try{localStorage.setItem("displaytoggle-flat-prototype",JSON.stringify(state));}catch{}},[state]);
  useEffect(()=>{if(!state.message)return;setToast(state.message);const timer=setTimeout(()=>setToast(""),3200);return()=>clearTimeout(timer);},[state.noticeId]);
  useEffect(()=>{const key=e=>{if(e.key==="Escape"){setDialog(null);setSubmenu(null);}};document.addEventListener("keydown",key);return()=>document.removeEventListener("keydown",key);},[]);
  useEffect(()=>{window.__prototype={getState:()=>stateRef.current,dispatch,setTweak};window.dispatchEvent(new Event("displaytoggle:ready"));},[setTweak]);
  const showSub = key => {clearTimeout(closeTimer.current);setSubmenu(key);};
  const closeSub = () => {clearTimeout(closeTimer.current);closeTimer.current=setTimeout(()=>setSubmenu(null),180);};
  const applyMethod = method => {if(!state.awake)return;dispatch({type:"SET_METHOD",method});setSubmenu(null);};
  const openDialog = kind => {setSubmenu(null);window.postMessage({type:"miaoda:tweaks:deactivate"},"*");setDialog(kind);};
  const badgeText = !state.awake ? "未开启" : state.method.kind==="duration" ? clockText((state.deadline-state.now)/1000)
    : state.method.kind==="indefinite" ? "无限期" : state.method.ids.length===1
    ? `${state.apps.find(a=>a.id===state.method.ids[0])?.name||"App"}运行中` : `${runningTargets(state).length}/${state.method.ids.length} 运行中`;
  const visibleStatus = state.awake||t.showStoppedStatus||t.statusPlacement==="旧版下方";
  const badge = inline => visibleStatus ? <span id="live-status" className={`status-badge ${state.awake?"":"stopped"} ${inline?"inline-badge":""}`}><span className="status-dot"></span>{badgeText}</span>:null;
  const timeMenu = unit => <div className="submenu" onMouseEnter={()=>clearTimeout(closeTimer.current)} onMouseLeave={closeSub}>
    {(unit==="hours"?[1,2,3,4,5,8,12,24]:[1,5,10,15,20,30,45,60]).map(value=><Row key={value} id={`${unit}-${value}`} label={`${value} ${unit==="hours"?"小时":"分钟"}`} selected={state.method.kind==="duration"&&state.method.unit===unit&&!state.method.custom&&state.method.value===value} onClick={()=>applyMethod({kind:"duration",unit,value,seconds:value*(unit==="hours"?3600:60),custom:false})}/>)}
    <div className="divider"></div><Row id={`custom-${unit}`} label={`自定义${unit==="hours"?"小时":"分钟"}…`} value={state.method.kind==="duration"&&state.method.unit===unit&&state.method.custom?methodLabel(state.method):null} selected={state.method.kind==="duration"&&state.method.unit===unit&&state.method.custom} onClick={()=>openDialog(unit)}/>
  </div>;
  const settingsRows = () => <>
    <Row id="method-indefinite" label="无限期" indented={t.flatMenu} disabled={!state.awake} selected={state.method.kind==="indefinite"} onClick={()=>applyMethod({kind:"indefinite"})}/>
    {["minutes","hours"].map(unit=><Row key={unit} id={`open-${unit}`} label={unit==="hours"?"小时":"分钟"} indented={t.flatMenu} disabled={!state.awake} value={state.method.kind==="duration"&&state.method.unit===unit?methodLabel(state.method):null} selected={state.method.kind==="duration"&&state.method.unit===unit} arrow open={state.awake&&submenu===unit} onMouseEnter={()=>showSub(unit)} onMouseLeave={closeSub} onClick={()=>showSub(submenu===unit?null:unit)}>{submenu===unit&&timeMenu(unit)}</Row>)}
    <Row id="method-apps" label="当 App 正在运行时…" indented={t.flatMenu} disabled={!state.awake} value={state.method.kind==="apps"?`${state.method.ids.length} 个 App`:null} selected={state.method.kind==="apps"} arrow onClick={()=>openDialog("apps")}/>
  </>;
  const scenario = kind => {setMenuOpen(true);setSubmenu(null);setDialog(null);dispatch({type:"SET_METHOD",method:kind==="apps"?{kind:"apps",ids:state.selectedApps}:{kind:"duration",unit:"minutes",value:2,seconds:120,custom:false}});if(!state.awake)dispatch({type:"TOGGLE_WAKE"});};
  return <div className={`prototype ${t.dark?"dark":""} ${t.compact?"compact":""}`} style={{"--accent":t.accentColor}} data-screen-label="undercurrent 一级菜单交互原型">
    <header className="topbar"><div className="brand"><Icon name="brand" size={21}/>undercurrent<span className="prototype-tag">本地交互原型</span></div><div className="toolbar"><button id="show-menu" onClick={()=>setMenuOpen(v=>!v)}>{menuOpen?"收起菜单":"展开菜单"}</button><button id="layout-tweaks" onClick={()=>window.postMessage({type:"miaoda:tweaks:activate"},"*")}>调整布局</button></div></header>
    <main className="workbench">
      <section className="menu-column"><div className="menu-label"><Icon name="display" size={17}/><span>菜单栏弹出菜单</span></div>
      {menuOpen?<div className="menu-shell"><MacGlass radius={18} dark={t.dark}><div className="menu-surface" id="native-menu">
        <div className="section-heading"><span>黑屏</span></div>
        <div className="menu-row screen-line">{state.black&&<span className="tick"><Icon name="check" size={14}/></span>}<button id="toggle-screen" className="screen-label" onClick={()=>dispatch({type:"TOGGLE_BLACK"})}>关闭所有屏幕</button><button className="help-button" aria-label="屏幕快捷键说明"><Icon name="help" size={16}/><span className="hover-help">使用快捷键 {shortcutText(state.shortcut)} 将关闭所有屏幕。<br/>再次使用快捷键 {shortcutText(state.shortcut)} 将恢复屏幕显示。</span></button><span className="shortcut">{shortcutText(state.shortcut)}</span></div>
        <Row label="设置黑屏快捷键…" onClick={()=>openDialog("shortcut")}/>
        <div className="divider"></div><div className="section-heading"><span>休眠</span>{t.statusPlacement==="标题右侧"&&badge(false)}</div>
        <div className="wake-panel">
          <div className="master-row"><span className="master-label">防止电脑自动休眠</span>{t.statusPlacement==="开关旁"&&badge(true)}<Switch id="wake-switch" label="防休眠总开关" on={state.awake} onClick={()=>{setSubmenu(null);dispatch({type:"TOGGLE_WAKE"});}}/></div>
          <div className={`wake-dependent ${state.awake?"":"disabled"}`}>
            <div className="dependent-caption"><span>保持唤醒时</span><button className="help-button" aria-label="保持唤醒时的锁屏行为说明"><Icon name="help" size={14}/><span className="hover-help">选项仅在防休眠会话期间生效。<br/>同时防止自动锁屏会保持显示器唤醒并抑制闲置屏保。<br/>手动锁屏与设备强制策略仍可能执行。</span></button></div>
            <div className="lock-choices" role="radiogroup" aria-label="保持唤醒时的锁屏行为">{[[false,"同时防止自动锁屏","prevent-auto-lock"],[true,"允许系统自动锁屏","allow-auto-lock"]].map(([allowed,label,id])=><button key={id} id={id} className={`lock-choice ${state.allowsAutoLock===allowed?"selected":""}`} role="radio" aria-checked={state.allowsAutoLock===allowed} disabled={!state.awake} onClick={()=>dispatch({type:"SET_AUTO_LOCK",allowed})}><span className="radio-mark"></span><span>{label}</span></button>)}</div>
        {t.statusPlacement==="旧版下方"&&<div className={`old-status ${state.awake?"active":""}`}>{state.awake?`已开启 · ${badgeText}`:"已关闭"}</div>}
            <div className="dependent-divider"></div><div className="dependent-caption keeping-caption">何时结束</div>
            {t.flatMenu?settingsRows():<Row id="method-group" label={`保持方式：${methodLabel(state.method)}`} indented disabled={!state.awake} arrow open={state.awake&&!!submenu} onMouseEnter={()=>showSub("group")} onMouseLeave={closeSub} onClick={()=>showSub(submenu?null:"group")}>{submenu&&<div className="submenu group-submenu" onMouseEnter={()=>clearTimeout(closeTimer.current)} onMouseLeave={closeSub}>{settingsRows()}</div>}</Row>}
          </div>
        </div>
        <div className="divider"></div><div className="section-heading"><span>系统</span></div>
        <Row id="startup" label="开机自启动" selected={state.startup} onClick={()=>dispatch({type:"TOGGLE_STARTUP"})}/>
        <Row label="检查更新…" onClick={()=>{setToast("已模拟检查更新；本原型不查询真实版本。");}}/>
        <Row label="退出" onClick={()=>{if(state.awake)dispatch({type:"TOGGLE_WAKE"});if(state.black)dispatch({type:"TOGGLE_BLACK"});setMenuOpen(false);}}/>
        <Row label="关于 undercurrent…" onClick={()=>openDialog("about")}/>
      </div></MacGlass></div>:<div className="menu-closed">菜单已收起，原型仍可继续体验。<br/><button onClick={()=>setMenuOpen(true)}>展开菜单</button></div>}
      </section>
      <aside className="inspector"><h1>一个总开关，<br/>两种保持唤醒方式。</h1><p>开启防休眠后，选择是否同时防止自动锁屏，再设置何时结束。它们属于同一个会话，关闭总开关后整组设置置灰。</p>
        <section className="inspector-block"><div className="inspector-title">当前锁屏选择</div><p id="auto-lock-explanation">{!state.awake?"防休眠未开启，自动锁屏由系统设置决定。":state.allowsAutoLock?"允许系统按原设置自动锁屏，防休眠会话继续运行。":"防休眠会话期间保持显示器唤醒，并抑制普通闲置屏保与自动锁屏。"}</p></section>
        <section className="inspector-block"><div className="inspector-title">体验场景</div><div className="scenario-buttons"><button id="demo-timer" onClick={()=>scenario("timer")}>体验 2 分钟计时</button><button id="demo-apps" onClick={()=>scenario("apps")}>体验 App 条件</button><button id="fast-forward" disabled={!state.awake||state.method.kind!=="duration"} onClick={()=>dispatch({type:"TICK",delta:60000})}>快进 1 分钟</button><button id="expire-now" disabled={!state.awake||state.method.kind!=="duration"} onClick={()=>dispatch({type:"TICK",delta:Math.max(0,state.deadline-state.now)+1})}>模拟到期</button></div><div className="simulate-settings"><span>模拟时间速度</span><select aria-label="模拟时间速度" value={speed} onChange={e=>setSpeed(Number(e.target.value))}><option value="1">正常</option><option value="60">60 倍</option><option value="600">600 倍</option></select></div></section>
        <section className="inspector-block"><div className="inspector-title">模拟 App 运行</div>{state.apps.map(a=><div className="app-runtime" key={a.id}><span className="app-runtime-label"><i className={`runtime-dot ${a.running?"running":""}`}></i>{a.name}</span><Switch mini label={`模拟${a.name}运行`} id={`running-${a.id}`} on={a.running} onClick={()=>dispatch({type:"APP_RUNNING",id:a.id})}/></div>)}</section>
        <section className="inspector-block"><div className="inspector-title">模拟显示器</div><div className="display-preview"><div className={`monitor ${state.black?"black":""}`}><span>屏幕 1</span></div><div className={`monitor ${state.black?"black":""}`}><span>屏幕 2</span></div></div><div className="status-debug">黑屏{state.black?"开启":"关闭"} · 防休眠{state.awake?"开启":"关闭"} · 保持方式：{methodLabel(state.method)}</div></section>
        <div className="prototype-note">仅模拟页面，不控制真实屏幕和系统休眠。快捷键只作展示，请用点击体验。App 名称和运行状态均为示例。</div><div className="scenario-buttons" style={{marginTop:13}}><button id="reset" onClick={()=>{dispatch({type:"RESET"});setMenuOpen(true);setSubmenu(null);setDialog(null);}}>恢复初始状态</button></div>
      </aside>
    </main>
    {dialog==="apps"&&<AppPicker state={state} onClose={()=>setDialog(null)} onSave={ids=>{applyMethod({kind:"apps",ids});setDialog(null);}}/>}
    {["minutes","hours"].includes(dialog)&&<DurationDialog unit={dialog} onClose={()=>setDialog(null)} onSave={method=>{applyMethod(method);setDialog(null);}}/>}
    {dialog==="shortcut"&&<ShortcutDialog shortcut={state.shortcut} onClose={()=>setDialog(null)} onSave={shortcut=>{dispatch({type:"SHORTCUT",shortcut});setDialog(null);}}/>}
    {dialog==="about"&&<Dialog title="关于 undercurrent" onClose={()=>setDialog(null)}><div className="about-icon"><Icon name="brand" size={37}/></div><h2>undercurrent</h2><div className="dialog-summary">一级菜单交互原型 · H5</div><div className="about-body">独立控制多显示器黑屏与电脑防休眠。支持无限期、分钟、小时和多个 App 的运行条件。</div><div className="about-body">累计模拟防休眠：{clockText(state.usage)}</div><a className="about-link" href="https://github.com/ygqwan/undercurrent" target="_blank" rel="noreferrer">https://github.com/ygqwan/undercurrent</a><div className="dialog-buttons"><button className="button primary" onClick={()=>setDialog(null)}>关闭</button></div></Dialog>}
    <TweaksPanel title="布局"><TweakSection label="信息位置"/><TweakRadio label="运行状态" value={t.statusPlacement} options={["标题右侧","开关旁","旧版下方"]} onChange={v=>setTweak("statusPlacement",v)}/><TweakToggle label="关闭时显示状态" value={t.showStoppedStatus} onChange={v=>setTweak("showStoppedStatus",v)}/><TweakToggle label="配置入口放在一级" value={t.flatMenu} onChange={v=>{setSubmenu(null);setTweak("flatMenu",v);}}/><TweakSection label="外观"/><TweakToggle label="紧凑间距" value={t.compact} onChange={v=>setTweak("compact",v)}/><TweakToggle label="深色外观" value={t.dark} onChange={v=>setTweak("dark",v)}/><TweakColor label="强调色" value={t.accentColor} options={["#1479ff","#2166d9","#365f96"]} onChange={v=>setTweak("accentColor",v)}/></TweaksPanel>
    {toast&&<div className="toast" role="status">{toast}</div>}
  </div>;
}
ReactDOM.createRoot(document.getElementById("root")).render(<App/>);

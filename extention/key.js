(()=>{
  if(globalThis.ssokKeysActive){
    try{if(chrome.runtime?.id&&globalThis.ssokKeyRuntime===chrome.runtime.id)return}catch{}
    if(globalThis.ssokKeyHandler){
      window.removeEventListener('keydown',globalThis.ssokKeyHandler,true);
      window.removeEventListener('keyup',globalThis.ssokKeyHandler,true);
    }
  }
  const onKey=e=>{
    const mode={F13:5,F14:6,F15:7,F16:8,F17:9,F18:9}[e.key];
    if(mode!==9&&globalThis.location&&!/^klef\.[a-z]{3}\.go\.kr$/.test(location.hostname))return;
    if(!mode||!e.isTrusted||e.repeat||!document.hasFocus()||e.ctrlKey||e.altKey||e.shiftKey||e.metaKey)return;
    if(e.type!=='keyup')return;
    if(!chrome.runtime?.id)return;
    e.preventDefault();
    e.stopImmediatePropagation();
    chrome.runtime.sendMessage({mode,...(e.key==='F18'?{resetPurchase:true}:{})}).catch(()=>{});
  };
  chrome.runtime.onMessage.addListener((msg,sender,reply)=>{
    if(msg?.check&&sender.id===chrome.runtime.id)reply({ready:true,version:2});
  });
  window.addEventListener('keydown',onKey,true);
  window.addEventListener('keyup',onKey,true);
  globalThis.ssokKeysActive=true;
  globalThis.ssokKeyHandler=onKey;
  globalThis.ssokKeyRuntime=chrome.runtime.id;
})();

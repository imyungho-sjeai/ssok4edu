async function restoreKeys(tabId){
  const ping=()=>chrome.tabs.sendMessage(tabId,{check:true},{frameId:0}).catch(()=>null);
  if((await ping())?.ready)return true;
  await chrome.scripting.executeScript({target:{tabId,allFrames:true},files:['key.js']});
  return !!(await ping())?.ready;
}

async function check(){
  const [tab]=await chrome.tabs.query({active:true,currentWindow:true});
  if(tab?.url&&/^https:\/\/[^/]*gmarket\.co\.kr\//.test(tab.url))return await chrome.runtime.sendMessage({diagnoseCart:true});
  if(!tab?.url||!/^https:\/\/klef\.[a-z]{3}\.go\.kr\//.test(tab.url))return '에듀파인 업무 탭을 열고 사이트 접근 권한을 확인하세요.';
  const ready=await restoreKeys(tab.id);
  if(!ready)return '단축키 수신 코드가 없습니다. 작성 내용을 보존한 뒤 에듀파인 탭을 새로고침하세요.';
  const [r]=await chrome.scripting.executeScript({target:{tabId:tab.id},world:'MAIN',func:()=>{
    function has(w){
      try{
        if(w.location.origin!==location.origin)return false;
        if(w.nexacro||w.application)return true;
        for(let i=0;i<w.frames.length;i++)if(has(w.frames[i]))return true;
      }catch{}
      return false;
    }
    return has(window);
  }});
  const [probe]=await chrome.scripting.executeScript({target:{tabId:tab.id},world:'MAIN',func:runSSOK,args:[{origin:new URL(tab.url).origin,mode:6,preview:true}]});
  return '단축키 수신 코드 확인\n'+(r.result?'Nexacro 화면 확인':'Nexacro를 찾지 못했습니다. 업무 화면을 확인하세요.')+'\n'+probe.result;
}
check().catch(e=>'접근 실패 · '+e.message).then(s=>document.getElementById('result').textContent=s);



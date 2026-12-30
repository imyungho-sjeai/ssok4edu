importScripts('engine.js');
let ssokPurchaseEpoch=0;
function parsePageUrl(value){
  if(typeof value!=='string'||!value.trim())return null;
  try{const url=new URL(value);return ['https:','http:'].includes(url.protocol)?url:null}catch{return null}
}
async function tabPageUrl(tab,sender){
  const current=parsePageUrl(tab?.url);
  if(current)return !sender||current.origin===sender.origin?current:null;
  for(const value of [sender?.url,sender?.tab?.url]){
    const url=parsePageUrl(value);
    if(url&&url.origin===sender?.origin)return url;
  }
  if(!Number.isInteger(tab?.id))return null;
  try{
    const [frame]=await chrome.scripting.executeScript({target:{tabId:tab.id},func:()=>location.href});
    const url=parsePageUrl(frame?.result);
    return url&&(!sender||url.origin===sender.origin)?url:null;
  }catch{return null}
}
const call=async data=>{
  const r=await fetch('http://127.0.0.1:49357/ssok',{method:'POST',redirect:'error',credentials:'omit',
    body:JSON.stringify(data),signal:AbortSignal.timeout(3500)});
  if(!r.ok)throw Error('SSOK 연결 종료');
  return r.json();
};
function poll(token,output,stop){
  const s=window.__ssokCard;
  if(!s||s.token!==token) return {done:'에듀파인 화면이 변경되었습니다.'};
  if(stop){s.cancel=true;delete window.__ssokCard;return {}}
  if(output!=null){delete s.input;s.output=output}
  s.deadline=Date.now()+12000;
  return {status:s.status||'',input:s.input||'',done:s.done||''};
}
async function shop(sender,job){
  const tabId=sender.tab.id;
  const execute=async options=>{
    const [frame]=await chrome.scripting.executeScript({target:{tabId},...options});
    return frame?.result;
  };
  if(/^https:\/\/klef\.[a-z]{3}\.go\.kr$/.test(sender.origin)){
    const session=await chrome.storage.session.get('purchase');
    const local=await chrome.storage.local.get(['ssokSavedPurchase','ssokPendingPurchase']);
    const pending=session.purchase||local.ssokPendingPurchase;
    const saved=local.ssokSavedPurchase;
    const previous=saved?.confirmed&&(!pending||saved.id===pending.id)?saved:(pending||saved);

    if(previous?.confirmed&&previous.confirmed.amountVersion!=='1.5.2'){
      const corrected={...previous,autoCartShown:false};
      delete corrected.confirmed;
      await chrome.storage.session.set({purchase:corrected});
      await chrome.storage.local.remove('ssokSavedPurchase');
      await chrome.storage.local.set({ssokPendingPurchase:corrected});
      return '배송비 계산 방식을 수정했습니다. 장바구니 금액을 다시 확인·저장해 주세요.';
    }
    if(previous?.confirmed&&previous.expires>Date.now()){
      if(previous.origin!==sender.origin||(!previous.source?.document&&previous.tabId!==tabId))return '구매내역을 가져온 원래 원인행위 탭에서 Win+9을 누르세요.';
      const applyJob={mode:9,origin:sender.origin,check:previous.id,source:previous.source||{rows:previous.rows},apply:previous.confirmed};
      let applied=await execute({world:'MAIN',func:runSSOK,args:[applyJob]});
      if(applied?.needsSourceConfirmation){
        const source=applied.source;
        const approved=await execute({world:'MAIN',func:(title,no,paid)=>{
          if(document.hidden||!document.hasFocus())return false;
          return window.confirm('이 원인행위에 저장한 구매내역을 반영할까요?\n'+
            '문서번호: '+no+'\n제목: '+title+'\n구매금액: '+paid.toLocaleString('ko-KR')+'원');
        },args:[source.title,source.document,previous.confirmed.paid]});
        if(!approved)return '취소했습니다. 저장한 구매내역은 유지됩니다.';
        applied=await execute({world:'MAIN',func:runSSOK,args:[{...applyJob,source}]});
      }
      if(!applied?.applied)return typeof applied==='string'?applied:'구매내역 반영 결과를 확인하세요.';
      await chrome.storage.session.remove('purchase');
      await chrome.storage.local.remove(['ssokSavedPurchase','ssokPendingPurchase']);
      return '구매내역 반영 완료 · 저장 전 품목·수량·금액과 원인행위총액을 확인하세요.';
    }

    if(previous?.site&&!previous.order&&previous.expires>Date.now()){
      const checked=await execute({world:'MAIN',func:runSSOK,args:[{mode:9,origin:sender.origin,check:previous.id,source:previous.source||{rows:previous.rows}}]});
      if(typeof checked!=='string'){
        let cartTab;
        try{cartTab=await chrome.tabs.get(previous.autoCartTab)}catch{}
        if(cartTab){
          await chrome.storage.session.set({purchase:{...previous,autoCartShown:false}});
          await chrome.tabs.update(cartTab.id,{active:true});
          await chrome.windows.update(cartTab.windowId,{focused:true});
          await autoCartDashboard(cartTab.id);
          return '장바구니 체크 후 대조창의 확인·저장을 누르세요. 쇼핑몰을 다시 선택할 필요는 없습니다.';
        }
        return '선택내역이 아직 저장되지 않았습니다. 장바구니를 다시 열어 확인·저장을 누르세요.';
      }
      if(!/처음 열린 원인행위와 품목표가 다릅니다|처음 가져온 품목|원인행위번호와 현재 문서가 다릅니다|다른 원인행위의 대조/.test(checked))return checked;
      // A different source with no confirmed purchase starts a new draft comparison below.
    }
    const review=previous?.order&&previous.expires>Date.now();
    if(review&&(previous.tabId!==tabId||previous.origin!==sender.origin))
      return '주문을 가져온 원래 원인행위 탭으로 돌아가세요. 새 작업은 구매 품목 확인 탭에서 품목을 지운 뒤 시작하세요.';
    const id=review?previous.id:crypto.randomUUID();
    const result=await execute({world:'MAIN',func:runSSOK,args:[{mode:9,origin:sender.origin,...(review?{check:id,source:previous.source||{rows:previous.rows}}:{begin:id})}]});
    if(typeof result==='string')return result;
    if(review){
      await chrome.tabs.create({url:chrome.runtime.getURL('shop.html')+'#review-'+id,windowId:sender.tab.windowId});
      return 'SSOK_SHOP_OK';
    }
    if(!Array.isArray(result?.rows)||!result.rows.length)throw Error('품목표를 확인하세요.');
    const rows=result.rows.map(({name,spec,qty,amount})=>{
      if(typeof name!=='string'||!name.trim()||typeof spec!=='string'||![qty,amount].every(x=>Number.isSafeInteger(x)&&x>0))
        throw Error('품목의 이름·수량·금액을 확인하세요.');
      return {name,spec,qty,amount};
    });
    const expires=Date.now()+60*60*1000;
    await chrome.storage.session.set({purchase:{rows,source:result.source,id,expires,origin:sender.origin,tabId}});
    await chrome.storage.local.set({ssokPendingPurchase:{rows,source:result.source,id,expires,origin:sender.origin,tabId}});
    chrome.alarms.create('ssok-purchase',{when:expires});
    await execute({func:(url,id)=>{
      document.getElementById('ssok-mall-picker')?.remove();
      const frame=document.createElement('iframe');
      frame.id='ssok-mall-picker';frame.title='쇼핑몰 선택';frame.src=url+'#'+id;
      frame.style.cssText='position:fixed;top:50%;left:50%;transform:translate(-50%,-50%);width:390px;height:270px;border:1px solid #bdcedb;border-radius:12px;box-shadow:0 8px 28px #0003;z-index:2147483647;background:white';
      const close=event=>{
        if(event.source===frame.contentWindow&&event.data?.ssokPickerClose===id){frame.remove();window.removeEventListener('message',close)}
      };
      window.addEventListener('message',close);
      document.body.append(frame);
      return true;
    },args:[chrome.runtime.getURL('picker.html'),id]});
    return 'SSOK_SHOP_OK';
  }
  const {purchase:p}=await chrome.storage.session.get('purchase');
  if(!p||p.expires<=Date.now())return '원인행위 화면에서 Win+9로 품목을 다시 가져오세요.';
  const url=await tabPageUrl(await chrome.tabs.get(tabId),sender);
  if(!url)return '현재 탭 주소를 확인할 수 없습니다. 작업할 탭에서 다시 Win+9을 누르세요.';
  const mall=host=>['11st.co.kr','gmarket.co.kr'].find(d=>host===d||host.endsWith('.'+d));
  if(p.site&&sender.frameId===0&&url.protocol==='https:'&&
     (p.site.origin===url.origin||(mall(url.hostname)&&mall(url.hostname)===mall(parsePageUrl(p.site.origin)?.hostname||'')))&&
     !(p.site.origin===url.origin&&p.site.path===url.pathname)&&
     /order|detail|purchase|history|buylist|shoppinginfo/i.test(url.pathname+url.search)&&
     !/checkout|orderform|paymentform/i.test(url.pathname)){
    const order=await execute({files:['order.js']});
    if(!order?.detail)return '결제 완료된 주문 상세 한 건을 열어 주세요. 장바구니 화면에서는 상품만 체크합니다.';
    if(p.order)return '이미 주문을 가져왔습니다. 원인행위에서 Win+9로 확인하거나 품목 지우기로 취소하세요.';
    await chrome.storage.session.set({purchase:{...p,order}});
    return '주문 상세에서 '+order.items.length+'개 품목을 읽었습니다. '+(order.paid?'결제금액 '+order.paid.toLocaleString('ko-KR')+'원. ':'결제금액 직접 확인 필요. ')+
      '원래 원인행위에서 Win+9를 누르면 수정안을 확인할 수 있습니다. 누르지 않으면 반영되지 않습니다.';
  }
  if(!p.site||p.site.origin!==url.origin||p.site.path!==url.pathname||sender.frameId!==0)
    return '선택한 쇼핑몰의 장바구니 화면에서 실행하세요.';
  await execute({files:['cart.js']});
  const channel='ssokCart'+job.token;
  const beat=async()=>call({token:job.token,status:'장바구니 비교 중'});
  await beat();
  const step=(msg,from,reply)=>{
    if(msg.cartStep!==channel||from.tab?.id!==tabId||from.frameId!==0||from.origin!==url.origin)return;
    chrome.storage.session.get('purchase').then(async data=>{
      if(data.purchase?.id!==p.id||data.purchase?.site?.origin!==url.origin)return false;
      return !(await beat()).stop;
    }).then(reply,()=>reply(false));
    return true;
  };
  chrome.runtime.onMessage.addListener(step);
  try{
    const answer=await execute({func:(purchase,key)=>globalThis.ssokCart.run(purchase,key),args:[p,channel]});
    return answer||'장바구니 화면을 다시 확인하세요.';
  }finally{chrome.runtime.onMessage.removeListener(step)}
}
chrome.alarms.onAlarm.addListener(async alarm=>{
  if(alarm.name!=='ssok-purchase')return;
  const {purchase}=await chrome.storage.session.get('purchase');
  if(purchase&&purchase.expires<=Date.now())await chrome.storage.session.remove('purchase');
});
async function resetSelectedPurchase(sender){
  ssokPurchaseEpoch++;
  const session=await chrome.storage.session.get('purchase');
  const local=await chrome.storage.local.get(['ssokSavedPurchase','ssokPendingPurchase']);
  const purchases=[session.purchase,local.ssokSavedPurchase,local.ssokPendingPurchase].filter(Boolean);
  await chrome.storage.session.remove('purchase');
  await chrome.storage.local.remove(['ssokSavedPurchase','ssokPendingPurchase']);
  await chrome.alarms.clear('ssok-purchase');
  const tabs=new Set([sender.tab.id,...purchases.flatMap(p=>[p.tabId,p.autoCartTab])].filter(Number.isInteger));
  for(const tabId of tabs){
    try{await chrome.scripting.executeScript({target:{tabId},func:()=>{
      globalThis.ssokCloseReport?.();
      document.getElementById('ssok-mall-picker')?.remove();
    }})}catch{}
  }
  return 'SSOK_SHOP_RESET';
}
async function work(mode,sender,resetPurchase=false){
  const tabId=sender.tab.id,origin=sender.origin;
  const tab=await chrome.tabs.get(tabId);
  const page=await tabPageUrl(tab,sender);
  if(!tab.active||!page||!(await chrome.windows.get(tab.windowId)).focused)return;
  const job=await call({mode});
  if(job.mode!==mode||!job.token)return;
  if(mode===9){
    let done;
    try{done=resetPurchase?await resetSelectedPurchase(sender):await shop(sender,job)}catch(e){done='Win+9 중단 · '+e.message}
    await call({token:job.token,done});
    return;
  }
  const exec=async(func,...args)=>{
    const [r]=await chrome.scripting.executeScript({target:{tabId},world:'MAIN',func,args});
    if(r?.result==null)throw Error('에듀파인 연결을 확인하세요.');
    return r.result;
  };
  const token=job.token;
  const tag=mode===6?'[Edge/Chrome '+chrome.runtime.getManifest().version+'] ':'';

  try{
    const error=await exec(runSSOK,{...job,origin});
    if(error){await call({token,done:tag+error});return}
    let output;
    for(;;){
      const state=await exec(poll,token,output??null,false);
      if(state.done)state.done=tag+state.done;
      const reply=await call({token,...state});
      if(reply.stop||state.done)break;
      output=reply.output;
      await new Promise(r=>setTimeout(r,180));
    }
  }catch(e){await call({token,done:tag+'중단 · '+e.message}).catch(()=>{})}
  finally{await exec(poll,token,null,true).catch(()=>{})}
}
chrome.runtime.onMessage.addListener(({mode,resetPurchase},sender,send)=>{
  if(sender.id!==chrome.runtime.id||!sender.tab||![5,6,7,8,9].includes(mode))return;
  if(!/^https:\/\/klef\.[a-z]{3}\.go\.kr$/.test(sender.origin)&&
     !(mode===9&&sender.frameId===0&&sender.origin?.startsWith('https://')))return;
  work(mode,sender,mode===9&&resetPurchase===true).then(()=>send(true),()=>send(false));
  return true;
});
importScripts('restore.js');
chrome.runtime.onInstalled.addListener(async()=>{
  const url=chrome.runtime.getManifest().content_scripts[0].matches;
  for(const tab of await chrome.tabs.query({url})){
    if(!tab.discarded)await restoreKeys(tab.id).catch(()=>{});
  }
});

async function reconnectTab(tabId){
  const tab=await chrome.tabs.get(tabId);
  if(tab.discarded)return;
  if(/^https:\/\/klef\.[a-z]{3}\.go\.kr\//.test(tab.url||'')){await restoreKeys(tabId);return}
  const session=await chrome.storage.session.get('purchase');
  const local=await chrome.storage.local.get(['ssokPendingPurchase','ssokSavedPurchase']);
  const p=session.purchase||local.ssokPendingPurchase||local.ssokSavedPurchase;
  if(p?.site&&p.expires>Date.now()){
    const url=parsePageUrl(tab.url);
    if(url&&url.origin===p.site.origin&&url.pathname.replace(/\/$/,'')===p.site.path.replace(/\/$/,''))await restoreKeys(tabId);
  }
}
chrome.runtime.onStartup.addListener(async()=>{
  for(const tab of await chrome.tabs.query({}))await reconnectTab(tab.id).catch(()=>{});
});
chrome.tabs.onActivated.addListener(({tabId})=>reconnectTab(tabId).catch(()=>{}));
chrome.tabs.onUpdated.addListener((tabId,change)=>{
  if(change.status==='complete')reconnectTab(tabId).catch(()=>{});
});
async function autoCartDashboard(tabId){
  const epoch=ssokPurchaseEpoch;
  if(autoCartBusy.has(tabId))return;
  let {purchase:p}=await chrome.storage.session.get('purchase');
    if(!p){
      p=(await chrome.storage.local.get('ssokPendingPurchase')).ssokPendingPurchase;
      if(epoch!==ssokPurchaseEpoch)return;
      if(p&&p.expires>Date.now())await chrome.storage.session.set({purchase:p});
    }
  if(epoch!==ssokPurchaseEpoch)return;
  if(!p||p.autoCartTab!==tabId||p.autoCartShown||p.expires<=Date.now())return;
  const tab=await chrome.tabs.get(tabId),url=await tabPageUrl(tab);
  if(!url||!p.site||typeof p.site.path!=='string')return;
  if(!tab.active||epoch!==ssokPurchaseEpoch)return;
    if(url.origin!==p.site.origin||url.pathname!==p.site.path){
      const expected=parsePageUrl(p.site.origin);
      if(!expected)return;
      const gmarket=host=>host==='gmarket.co.kr'||host.endsWith('.gmarket.co.kr');
      const sameGmarketCart=url.protocol==='https:'&&gmarket(expected.hostname)&&gmarket(url.hostname)&&/\/(?:cart|basket)(?:\/|$)/i.test(url.pathname);
      const samePath=url.origin===p.site.origin&&url.pathname.replace(/\/$/,'')===p.site.path.replace(/\/$/,'');
      if(!sameGmarketCart&&!samePath)return;
      p.site={...p.site,origin:url.origin,path:url.pathname,url:url.href};
      await chrome.storage.session.set({purchase:p});
      await chrome.storage.local.set({ssokPendingPurchase:p});
    }
  autoCartBusy.add(tabId);
  try{
    if(epoch!==ssokPurchaseEpoch)return;
    await chrome.scripting.executeScript({target:{tabId},files:['cart.js']});
    if(epoch!==ssokPurchaseEpoch)return;
    const [reply]=await chrome.scripting.executeScript({target:{tabId},func:async purchase=>{
              if(document.hidden)return false;
        const shown=await globalThis.ssokCart.run({...purchase,dashboardOnly:true},'')==='SSOK_SHOP_OK';
        if(globalThis.ssokCart.scan().length)return shown;
        for(let i=0;i<100;i++){
          if(document.hidden)return false;
          if(globalThis.ssokCart.scan().length){
            return await globalThis.ssokCart.run({...purchase,dashboardOnly:true},'')==='SSOK_SHOP_OK';
          }
          await new Promise(resolve=>setTimeout(resolve,300));
        }
        return shown;},args:[p]});
    if(epoch!==ssokPurchaseEpoch){
      await chrome.scripting.executeScript({target:{tabId},func:id=>{
        if(globalThis.ssokReportPurchaseId===id)globalThis.ssokCloseReport?.();
      },args:[p.id]}).catch(()=>{});
      return;
    }
    const {purchase:current}=await chrome.storage.session.get('purchase');
    if(reply?.result&&current?.id===p.id)await chrome.storage.session.set({purchase:{...current,autoCartShown:true}});
  }finally{autoCartBusy.delete(tabId)}
}
const autoCartBusy=new Set();
chrome.tabs.onUpdated.addListener((id,change)=>{if(change.status==='complete')autoCartDashboard(id).catch(()=>{})});
chrome.tabs.onActivated.addListener(({tabId})=>autoCartDashboard(tabId).catch(()=>{}));

async function saveSelectedCart(message,sender){
  const {purchase:p}=await chrome.storage.session.get('purchase');
  if(!p||p.id!==message.id||p.expires<=Date.now())throw Error('품목 목록이 만료되었거나 변경되었습니다.');
  const tab=Number.isInteger(sender.tab?.id)?await chrome.tabs.get(sender.tab.id):sender.tab;
  const tabUrl=await tabPageUrl(tab,sender);
  if(!tabUrl||sender.frameId!==0||sender.origin!==p.site?.origin||tabUrl.pathname!==p.site?.path)throw Error('선택한 장바구니에서 확인하세요.');
  const updates=message.updates;
  if(!Array.isArray(updates)||updates.length!==p.rows.length||!updates.some((x,i)=>x&&!/^(배송비|택배비|운송비|운임)(?:[\s(（:：].*)?$/.test(p.rows[i].name))||updates.some((x,i)=>x!==null&&(
    !x||typeof x!=='object'||typeof x.name!=='string'||!x.name.trim()||typeof x.spec!=='string'||!Number.isSafeInteger(x.qty)||x.qty<=0||!Number.isSafeInteger(x.amount)||x.amount<0||(x.amount===0&&!(x.shippingRow&&/^(배송비|택배비|운송비|운임)(?:[\s(（:：].*)?$/.test(p.rows[i].name))))))
    throw Error('품목·수량·배송비 포함 금액을 확인하세요.');
  const confirmed=updates.map((x,i)=>x===null?null:({name:x.name.trim(),spec:x.spec,qty:x.qty,unit:x.amount/x.qty,amount:x.amount,...(x.shippingRow&&/^(배송비|택배비|운송비|운임)(?:[\s(（:：].*)?$/.test(p.rows[i].name)?{shippingRow:true}:{})}));
  const paid=confirmed.reduce((sum,x)=>sum+(x?.amount||0),0);
  if(!Number.isSafeInteger(paid))throw Error('총액을 확인하세요.');
  const saved={...p,confirmed:{updates:confirmed,paid,...(confirmed.some(x=>x===null)?{partial:true}:{}),savedAt:Date.now(),amountVersion:'1.5.2'}};
  await chrome.storage.session.set({purchase:saved});
  await chrome.storage.local.set({ssokSavedPurchase:saved});
  await chrome.storage.local.remove('ssokPendingPurchase');
  return {ok:true};
}
chrome.runtime.onMessage.addListener((message,sender,reply)=>{
  if(!message.saveCartSelection||sender.id!==chrome.runtime.id)return;
  saveSelectedCart(message.saveCartSelection,sender).then(reply,e=>reply({ok:false,error:e.message}));
  return true;
});

chrome.runtime.onMessage.addListener((message,sender,reply)=>{
  if(!message.diagnoseCart||sender.id!==chrome.runtime.id||!sender.url?.startsWith(chrome.runtime.getURL('check.html')))return;
  (async()=>{
    const [tab]=await chrome.tabs.query({active:true,currentWindow:true});
    const url=await tabPageUrl(tab);
    if(!url)return '현재 탭 주소를 확인할 수 없습니다. 장바구니 탭에서 다시 확인하세요.';
    if(!/\.gmarket\.co\.kr$/.test(url.hostname))return 'G마켓 장바구니를 열어 주세요.';
    const session=await chrome.storage.session.get('purchase');
    const local=await chrome.storage.local.get(['ssokPendingPurchase','ssokSavedPurchase']);
    const p=session.purchase||local.ssokPendingPurchase||local.ssokSavedPurchase;
    if(!p||p.expires<=Date.now())return '유효한 품의 목록이 없습니다. 원인행위에서 Win+9을 누르고 G마켓을 선택하세요.';
    if(p.confirmed)return '저장된 구매내역이 있습니다. 원래 원인행위에서 Win+9으로 반영하세요.';
    const permitted=await chrome.permissions.contains({origins:[url.origin+'/*']});
    if(!permitted)return 'G마켓 사이트 접근이 허용되지 않았습니다. 원인행위에서 G마켓을 다시 선택해 주세요.';
    if(!/\/(?:cart|basket)(?:\/|$)/i.test(url.pathname))return 'G마켓 장바구니 주소를 확인하세요.';
    const linked={...p,site:{origin:url.origin,path:url.pathname,url:url.href},autoCartTab:tab.id,autoCartShown:false};
    await chrome.storage.session.set({purchase:linked});
    await chrome.storage.local.set({ssokPendingPurchase:linked});
    await autoCartDashboard(tab.id);
    const [probe]=await chrome.scripting.executeScript({target:{tabId:tab.id},func:()=>{
      const items=globalThis.ssokCart?.scan()||[];
      return {count:items.length,names:items.slice(0,2).map(x=>x.name)};
    }});
    return 'G마켓 상품 '+(probe?.result?.count??0)+'건\n품의 '+p.rows.length+'건 연결\n'+(probe?.result?.names||[]).join('\n')+'\n대조창을 표시했습니다.';
  })().then(reply,e=>reply('연결 실패 · '+e.message));
  return true;
});

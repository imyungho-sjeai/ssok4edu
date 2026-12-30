'use strict';
const $=q=>document.querySelector(q);
const message=text=>$('#status').textContent=text;
const won=n=>n.toLocaleString('ko-KR')+'원';
const reviewing=location.hash.startsWith('#review-');
const id=location.hash.slice(reviewing?8:1);
const registration='ssok-cart-keys';
async function current(){
  const {purchase:p}=await chrome.storage.session.get('purchase');
  if(!p||p.id!==id||p.expires<=Date.now())throw Error('만료되었거나 교체된 목록입니다. 원인행위에서 Win+9로 다시 시작하세요.');
  return p;
}
async function openCart(address){
  try{
    const url=new URL(address);
    if(url.protocol!=='https:'||url.username||url.password||url.port||url.pathname.includes('*')||
       !/(cart|basket|baguni|장바구니)/i.test(decodeURIComponent(url.pathname))||
       /(?:checkout|payment|orderform|buyNow)/i.test(url.pathname)||/\.go\.kr$/i.test(url.hostname))
      throw Error('HTTPS 장바구니 전용 주소를 입력하세요. 일반 상품·결제 페이지에서는 사용할 수 없습니다.');
    const domain=['11st.co.kr','gmarket.co.kr'].find(d=>url.hostname.endsWith('.'+d));
    const matches=[domain?'https://*.'+domain+'/*':url.origin+'/*'];
    const allowed=await chrome.permissions.request({origins:matches});
    if(!allowed)throw Error('사이트 접근을 허용해야 장바구니를 읽을 수 있습니다.');
    const p=await current();
    if(p.order)throw Error('주문이 이미 있습니다. 원인행위에서 Win+9를 누르세요.');
    const options={id:registration,matches,js:['key.js'],runAt:'document_start',persistAcrossSessions:false};
    const previous=await chrome.scripting.getRegisteredContentScripts({ids:[registration]});
    if(previous.length)await chrome.scripting.updateContentScripts([options]);
    else await chrome.scripting.registerContentScripts([options]);
    p.site={origin:url.origin,path:url.pathname};
    await chrome.storage.session.set({purchase:p});
    await chrome.tabs.create({url:url.href});
    message('장바구니에서 Win+9를 누르세요. 품목을 다시 가져오면 이 목록은 만료됩니다.');
  }catch(e){message(e.message)}
}
function clearView(text){
  document.querySelectorAll('button').forEach(b=>b.disabled=true);
  $('tbody').replaceChildren();
  document.getElementById('review')?.remove();
  $('#count').textContent=$('#sum').textContent='';
  message(text);
}
current().then(p=>{
  $('#clear').onclick=async()=>{await current();await chrome.storage.session.remove('purchase')};
  chrome.storage.onChanged.addListener((changes,area)=>{
    if(area==='session'&&changes.purchase&&changes.purchase.newValue?.id!==id)clearView('목록이 삭제되었거나 교체되었습니다.');
  });
  if(reviewing)return reviewOrder(p);
  for(const row of p.rows){
    const tr=$('tbody').insertRow();
    for(const value of [row.name,row.spec||'–',row.qty,won(row.amount)])tr.insertCell().textContent=value;
  }
  $('#count').textContent=p.rows.length+'개 품목 · 원인행위 품목표 기준';
  $('#sum').textContent='합계  '+won(p.rows.reduce((sum,r)=>sum+r.amount,0));
  $('#eleven').onclick=()=>openCart('https://buy.11st.co.kr/cart/CartAction.tmall?method=getCartList');
  $('#gmarket').onclick=()=>openCart('https://cart.gmarket.co.kr/ko/pc/cart/');
  $('#more').onclick=()=>{$('#other').hidden=false;$('input').focus()};
  $('#other').onsubmit=e=>{e.preventDefault();openCart($('input').value.trim())};
}).catch(e=>clearView(e.message));

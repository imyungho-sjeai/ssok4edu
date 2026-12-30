const id=location.hash.slice(1),$=s=>document.querySelector(s);
const close=()=>parent.postMessage({ssokPickerClose:id},'*');
$('#close').onclick=close;
async function openCart(address){
  try{
    const url=new URL(address);
    if(url.protocol!=='https:'||url.username||url.password||url.port||url.pathname.includes('*')||
      !/(cart|basket|baguni|장바구니)/i.test(decodeURIComponent(url.pathname))||
      /checkout|payment|orderform|buyNow/i.test(url.pathname)||/\.go\.kr$/.test(url.hostname))throw Error('장바구니 주소를 입력하세요.');
    const domain=['11st.co.kr','gmarket.co.kr'].find(d=>url.hostname===d||url.hostname.endsWith('.'+d));
    const matches=[domain?'https://*.'+domain+'/*':url.origin+'/*'];
    const permitted=await chrome.permissions.request({origins:matches});
    if(!permitted)throw Error('장바구니 접근을 허용해 주세요.');
    const {purchase:p}=await chrome.storage.session.get('purchase');
    if(!p||p.id!==id||p.expires<=Date.now())throw Error('목록이 만료되었습니다. Win+9로 다시 시작하세요.');
    const options={id:'ssok-cart-keys',matches,js:['key.js'],runAt:'document_start',persistAcrossSessions:false};
    if((await chrome.scripting.getRegisteredContentScripts({ids:[options.id]})).length)await chrome.scripting.updateContentScripts([options]);
    else await chrome.scripting.registerContentScripts([options]);
    const tab=await chrome.tabs.create({url:'about:blank'});
    const pending={...p,site:{origin:url.origin,path:url.pathname,url:url.href},autoCartTab:tab.id,autoCartShown:false};
    await chrome.storage.session.set({purchase:pending});
    await chrome.storage.local.set({ssokPendingPurchase:pending});
    await chrome.tabs.update(tab.id,{url:url.href});
    close();
  }catch(e){$('#status').textContent=e.message}
}
$('#eleven').onclick=()=>openCart('https://buy.11st.co.kr/cart/CartAction.tmall?method=getCartList');
$('#gmarket').onclick=()=>openCart('https://cart.gmarket.co.kr/ko/pc/cart/');
$('#more').onclick=()=>{$('#other').hidden=false;$('#url').focus()};
$('#other').onsubmit=e=>{e.preventDefault();openCart($('#url').value.trim())};

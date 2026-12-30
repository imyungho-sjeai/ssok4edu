// Read only visible order fields. Never retain order numbers, addresses or buyer information.
(()=>{
  const visible=e=>e.getClientRects().length&&getComputedStyle(e).visibility!=='hidden';
  const all=(el,s)=>[...el.querySelectorAll(s)].filter(visible);
  const text=e=>e?.innerText?.trim()||'';
  const number=s=>{
    const m=String(s||'').trim().match(/^(?:수량|결제금액|주문금액|상품금액)?\s*[:：]?\s*(\d{1,3}(?:,\d{3})+|\d+)\s*(?:원|개|EA)?$/i);
    const n=m&&Number(m[1].replaceAll(',',''));
    return Number.isSafeInteger(n)&&n>0?n:null;
  };
  const values=(el,sel,attr)=>[...new Set(all(el,sel).map(e=>e.getAttribute(attr)||text(e)).filter(Boolean))];
  const only=a=>a.length===1?a[0]:null;
  const body=document.body.innerText;
  if(!/주문\s*(?:상세|내역\s*상세|정보\s*상세)|구매\s*상세/.test(document.title+'\n'+body)||
    !/결제\s*(?:완료|금액|정보|수단)|배송\s*(?:준비|중|완료)|구매\s*확정/.test(body)||
    /입금\s*대기|미결제|결제\s*실패|취소\s*완료|환불\s*완료/.test(body))return null;
  const totals=values(document,'[data-paid-total],.total_paid,.payment-total,.text__payment-total','data-paid-total').map(number);
  for(const el of all(document,'dt,th,span,strong,em,div,label')){
    if(!/^(?:총|최종|실제|실)?결제금액$/.test(text(el).replace(/\s/g,'')))continue;
    const amount=number(text(el.nextElementSibling))||number(text(el.parentElement).replace(text(el),''));
    if(amount)totals.push(amount);
  }
  const paid=only([...new Set(totals.filter(Boolean))]);
  const names='[data-product-name],.text__item-title,.text__item-name,.link__item-name,.prd_name,.prdName,.prd_tit,.product-name,.item_name,.goods_name,a[href*="ItemNo=" i],a[href*="/products/"],a[href*="prdNo=" i]';
  const items=[],seen=new Set();
  for(const el of all(document,names)){
    const name=el.dataset.productName||text(el);
    if(!name||name.length>250)continue;
    for(let root=el.parentElement;root&&root!==document.body;root=root.parentElement){
      if(seen.has(root)||values(root,names,'data-product-name').length!==1)break;
      const quantities=values(root,'[data-quantity],.quantity,.text__quantity,.qty,.prd_qty,.count','data-quantity');
      const qty=number(only(quantities))||number(text(root).match(/수량\s*[:：]?\s*(\d+)\s*개?/)?.[1]);
      const amount=number(only(values(root,'[data-line-total],.total_price,.sum_price,.item-total,.total-price,.text__total-price,.text__price-total,.price_total','data-line-total')));
      if(!qty&&!amount)continue;
      const spec=only(values(root,'[data-option-name],.text__option,.option_name,.option_txt,.prd_option,.product-option','data-option-name'))||'';
      items.push({name,spec:spec.slice(0,180),qty,amount});
      seen.add(root);break;
    }
  }
  return {detail:true,items,paid};
})();

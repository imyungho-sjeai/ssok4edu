// Isolated content script. Only native, individual item checkboxes are actionable.
globalThis.ssokCart=(()=>{
  const normalize=v=>String(v??'').normalize('NFKC').toLowerCase().replace(/[\s()[\]{}]+/g,'');
  const title=x=>{
    const name=normalize(x.name), spec=normalize(x.spec);
    return spec&&name!==spec&&!name.endsWith(spec)?name+spec:name;
  };
  const won=n=>n==null?'금액 미확인':n.toLocaleString('ko-KR')+'원';
  function similarity(a,b){
    const pairs=s=>new Set(Array.from({length:s.length-1},(_,i)=>s.slice(i,i+2)));
    const left=pairs(a),right=pairs(b);
    return 2*[...left].filter(k=>right.has(k)).length/(left.size+right.size||1);
  }
  function differences(row,item){
    const out=[];
    if(normalize(row.name)!==normalize(item.name))out.push('품목명 차이');
    const a=normalize(row.spec),b=normalize(item.spec);
    if(a!==b)out.push(a&&b?'옵션 차이':a?'옵션 확인 필요':'장바구니 옵션 확인');
    if(item.qty==null)out.push('수량 미확인');
    else if(item.qty!==row.qty)out.push('수량 '+row.qty+' → '+item.qty+'개');
    if(!item.amount)out.push('금액 미확인');
    else if(item.amount!==row.amount){
      const delta=item.amount-row.amount;
      out.push('금액 '+won(row.amount)+' → '+won(item.amount)+' · '+won(Math.abs(delta))+(delta>0?' 초과':' 적음'));
    }
    return out;
  }
  function candidateScore(row,item){
    const clean=v=>normalize(v).replace(/[^\p{L}\p{N}]/gu,'');
    const query=clean([row.name,row.spec].join(' ')),name=clean(item.name),full=clean([item.name,item.spec].join(' '));
    const tokens=String(row.name+' '+(row.spec||'')).normalize('NFKC').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(x=>x.length>=2);
    if(!query||!tokens.length)return 0;
    const coverage=tokens.filter(t=>full.includes(t)).length/tokens.length;
    const contained=query.length>=2&&full.includes(query);
    return (contained?.7:coverage*.6)+similarity(query,full)*.25+similarity(clean(row.name),name)*.15;
  }
  function compare(row,rows,items){
    const key=title(row),matches=items.filter(item=>title(item)===key);
    const item=matches[0];
    if(matches.length===1&&rows.filter(r=>title(r)===key).length===1){
      const reasons=differences(row,item);
      if(key.length<3||/^(기타|잡화|사무용품|학습준비물|소모품|미술용품)$/.test(key))reasons.push('상세 규격 확인');
      if(item.blocked)reasons.push('옵션·선택 가능 여부 확인');
      if(item.checked)reasons.push('이미 선택됨');
      return {item,why:reasons.join(' · '),ok:!reasons.length};
    }
    const candidates=items.map(item=>({item,score:candidateScore(row,item)}))
      .filter(x=>x.score>=.28)
      .sort((a,b)=>b.score-a.score||differences(row,a.item).length-differences(row,b.item).length)
      .slice(0,5);
    return {why:matches.length>1?'같은 품목의 여러 옵션 · 직접 선택':candidates.length?'유사 후보 · 차이 확인 후 직접 선택':'관련 상품을 찾지 못했습니다.',
      suggest:candidates.map(x=>x.item)};
  }

  const nameSelectors=[
    '[data-product-name]','[data-item-name]','.text__item-title','.text__item-name','.link__item-name',
    '.text__goods-name','.prd_name','.prdName','.prd_tit','.product-name','.item_name','.goods_name',
    '.c_product_name','.c_product_name a','.c_product_title','.c_product_info_title','.c_prd_name','.c_prd_name a','.box__item-title a','.link__item-title','.product_name','.prd_info .name','.c_product_title a',
    'a[href*="ItemNo=" i]','a[href*="/products/"]','a[href*="prdNo=" i]'
  ];
  const optionSelector='.c_product_option,.c_option,.c_prd_option,.c_product_info_option,[data-option-name],.text__option,.text__option-name,.option_name,.option_txt,.prd_option,.opt_name,.product-option,[class*="option-value"]';
  const qtySelector='.box__control-quantity input,input[id*="qty" i],input[id*="quantity" i],input[name*="orderCnt" i],.c_quantity input,.c_product_quantity input,input[name*="ordQty" i],[data-quantity],input[type="number"],input[name*="qty" i],input[name*="quantity" i],input[class*="quantity"],input[class*="count"],input[title*="수량"],input[aria-label*="수량"],.text__quantity,.quantity,.prd_qty,.box__quantity input,.quantity input,.c_quantity input';
  const amountSelector='.box__price .text__value,.box__price-seller .text__value,.box__price-total .text__value,.c_product_price,.c_prd_price,.c_price,.c_product_price strong,.c_prd_price strong,[data-line-total],.text__price-total,.text__total-price,.box__total-price,.total_price,.totalPrice,.sum_price,.price_sum,.price_total,.item-total,.total-price,.box__item-price,.price_detail,.text__price,.price';
  const text=el=>(el?.innerText||el?.textContent||'').trim();
  const visible=e=>e.getClientRects().length>0&&getComputedStyle(e).visibility!=='hidden';
  const all=(root,selector)=>[...root.querySelectorAll(selector)].filter(visible);
  const unique=a=>[...new Set(a.filter(Boolean))];
  function singleNumber(raw){
    const m=String(raw).trim().match(/^(?:(?:수량|상품금액|합계|총액|판매가|결제예정금액)\s*:?\s*)?(\d{1,3}(?:,\d{3})+|\d+)\s*(?:원|개)?$/);
    const n=m&&Number(m[1].replaceAll(',',''));
    return Number.isSafeInteger(n)&&n>0?n:null;
  }
  function readPrice(root,qty){
    const elements=all(root,amountSelector).filter(el=>!el.closest('del,s,strike'));
    const totals=elements.filter(el=>/total|sum_price|price_sum/i.test(el.className)||el.hasAttribute('data-line-total'));
    const fields=totals.length?totals:elements;
    const amounts=unique(fields.map(el=>singleNumber(el.dataset.lineTotal||text(el))));
    if(amounts.length!==1)return null;
    // An unlabeled price might be the unit price. Never treat it as a multi-unit total.
    if(qty!==1&&!totals.length)return null;
    return amounts[0];
  }
  function readShipping(raw){
    const visible=String(raw??'').replace(/\u00a0/g,' ');
    // Free-shipping thresholds and tooltip examples are not shipping charges.
    const cleaned=visible.replace(/(?:이\s*상품\s*)?[\d,]+\s*원\s*이상\s*(?:구매\s*(?:시|하면)\s*)?무료\s*(?:배송)?/g,'');
    if(/무료\s*배송/.test(cleaned))return 0;
    const fees=unique([...cleaned.matchAll(/(?:선결제\s*)?배송비\s*(?:배송비\s*)?([\d,]+)\s*원(?!\s*(?:이상|부터))/g)]
      .map(m=>Number(m[1].replaceAll(',',''))).filter(n=>Number.isSafeInteger(n)&&n>=0));
    return fees.length===1?fees[0]:null;
  }
  function scanEleven(){
    const items=[];
    for(const root of all(document,'[id^="bunchPrdWrap_"]')){
      const boxes=[...root.querySelectorAll('input[type="checkbox"][id^="bcktSeqBunch_"]')];
      if(boxes.length!==1)continue;
      const box=boxes[0],links=all(root,'a[href*="/products/"]');
      const name=unique(links.map(a=>a.querySelector('img[alt]')?.alt||a.getAttribute('title')||text(a)));
      if(name.length!==1)continue;

      const quantities=[...root.querySelectorAll('[id^="btnModifyQtyInit_"]')];
      const quantityValues=unique(quantities.flatMap(el=>[text(el),el.textContent,el.getAttribute('aria-label'),el.getAttribute('title')])
        .filter(Boolean).map(raw=>{
          const m=String(raw).match(/현재수량\s*([\d,]+)/)||String(raw).match(/^\s*([\d,]+)\s*(?:수량선택)?\s*$/);
          return m?singleNumber(m[1]):null;
        }));
      const qty=quantityValues.length===1?quantityValues[0]:null;
      const priceBoxes=all(root,'[id^="price_box_"]');
      const priceText=text(root);
      const prices=unique([...priceText.matchAll(/할인모음가[\s\S]{0,100}?(\d[\d,]*)\s*원/g)].map(m=>singleNumber(m[1])));
      const amount=prices.length===1?prices[0]:null;
      const options=unique(all(root,'li').map(text).filter(t=>/^옵션\s*\S/.test(t)).map(t=>t.replace(/^옵션\s*[:：]?\s*/,'')));
      const blocked=box.disabled||box.indeterminate||options.length>1||!qty||!amount||/품절|판매중지|구매불가|판매종료/.test(text(root));
            const shipping=readShipping(text(root));
      items.push({box,root,name:name[0],spec:options.join(' '),qty,amount,shipping,blocked,checked:box.checked});
    }
    return items;
  }
  function scanGmarket(){
    const items=[];
    for(const box of document.querySelectorAll('input[type="checkbox"]')){
      if(/Seller_|all|전체/i.test(box.id+' '+box.name+' '+box.getAttribute('aria-label')))continue;
      for(let root=box.parentElement;root&&root!==document.body;root=root.parentElement){
        const links=all(root,'a[href*="goodsCode=" i]');
        const quantities=all(root,'input[id^="qty-"],input[aria-label="상품수량"]');
        if(!links.length||!quantities.length)continue;
        if(root.querySelectorAll('input[type="checkbox"]').length!==1)break;
        const names=unique(links.map(a=>text(a).replace(/^상품명\s*[:：]\s*/,'')));
        const qtys=unique(quantities.map(q=>singleNumber(q.value)));
        const raw=text(root),price=raw.match(/상품\s*금액\s*[:：]\s*((?:[\d,]+\s*원\s*)+)/);
        const prices=price?[...price[1].matchAll(/([\d,]+)\s*원/g)].map(m=>singleNumber(m[1])):[];
        if(names.length!==1||!prices.length)continue;
        const qty=qtys.length===1?qtys[0]:null,amount=prices.at(-1);
        const options=unique(all(root,optionSelector).map(text));
        let shipping=readShipping(raw),shippingGroup='';
        for(let group=root.parentElement;group&&group!==document.body;group=group.parentElement){
          const sellers=group.querySelectorAll('input[id^="Seller_"]');
          if(sellers.length>1)break;
          if(sellers.length===1){
            const delivery=text(group).split(/에서\s*담은\s*장바구니\s*상품\s*소계/)[0];
            shipping=readShipping(delivery);shippingGroup=sellers[0].id;break;
          }
        }
        const blocked=box.disabled||box.indeterminate||!qty||!amount||options.length>1||/품절|판매중지|구매불가/.test(raw);
        items.push({box,root,name:names[0],spec:options.join(' '),qty,amount,shipping,shippingGroup,blocked,checked:box.checked});
        break;
      }
    }
    items.forEach(item=>{item.shippingFee=item.shipping});
    const charged=new Set();
    for(const item of items.filter(x=>x.checked&&x.shippingGroup&&x.shipping!=null)){
      if(charged.has(item.shippingGroup))item.shipping=0;
      else charged.add(item.shippingGroup);
    }
    return items;
  }

  function scan(){
    if(/(^|\.)gmarket\.co\.kr$/.test(location.hostname))return scanGmarket();
    if(/(^|\.)11st\.co\.kr$/.test(location.hostname))return scanEleven();
    const found=[];
    for(const box of document.querySelectorAll('input[type=checkbox]')){
      if(/전체|일괄|판매자선택|배송그룹|checkall|selectall/i.test(normalize([box.name,box.id,box.title,box.getAttribute('aria-label'),...[...box.labels].map(text)].join(' '))))continue;
      for(let root=box.parentElement;root&&root!==document.body;root=root.parentElement){
        if(root.querySelectorAll('input[type=checkbox]').length!==1)continue;
        if(!visible(root))continue;
        const names=nameSelectors.map(sel=>unique(all(root,sel).map(el=>el.dataset.productName||el.dataset.itemName||text(el)))).find(a=>a.length);
        if(!names)continue;
        if(names.length!==1)break;
        const quantities=all(root,qtySelector);
        if(!quantities.length||!all(root,amountSelector).length)continue;
        const values=unique(quantities.map(el=>singleNumber(el.dataset.quantity||el.value||text(el))));
        const qty=values.length===1?values[0]:null;
        const options=unique(all(root,optionSelector).map(el=>(el.dataset.optionName||text(el)).replace(/^옵션\s*[:：]\s*/,'')));
        const blocked=box.matches(':disabled')||box.indeterminate||box.getAttribute('aria-disabled')==='true'||
          (!visible(box)&&![...box.labels].some(visible))||box.hasAttribute('aria-controls')||
          options.length>1||quantities.filter(el=>el.tagName==='INPUT').length>1||
          /품절|판매중지|구매불가|판매종료/.test(normalize(text(root)))||
          (/(옵션|색상|사이즈)\s*[:：]/.test(text(root))&&!options.length);
        const shipping=readShipping(text(root));
        found.push({box,root,name:names[0],spec:options.join(' '),qty,amount:readPrice(root,qty),shipping,blocked,checked:box.checked});
        break;
      }
    }
    return found;
  }

  const shippingRow=row=>/^(배송비|택배비|운송비|운임)(?:[\s(（:：].*)?$/.test(String(row.name||'').trim());
  function purchaseUpdates(rows,chosen){
    const fees=rows.map((row,i)=>shippingRow(row)?i:-1).filter(i=>i>=0);
    const valid=item=>item&&Number.isSafeInteger(item.qty)&&item.qty>0&&Number.isSafeInteger(item.amount)&&item.amount>0&&Number.isSafeInteger(item.shipping)&&item.shipping>=0;
    const products=chosen.filter((item,i)=>!shippingRow(rows[i])&&valid(item));
    const seen=new Set();
    const freight=item=>{
      if(item.shippingGroup){if(seen.has(item.shippingGroup))return 0;seen.add(item.shippingGroup)}
      return item.shippingFee??item.shipping;
    };
    const charges=new Map(products.map(item=>[item,freight(item)]));
    const totalShipping=[...charges.values()].reduce((sum,n)=>sum+n,0);
    const allocations=new Map();let pending=0,pendingCount=0;
    rows.forEach((row,i)=>{
      if(shippingRow(row)){allocations.set(i,{amount:pending,count:pendingCount});pending=0;pendingCount=0}
      else if(valid(chosen[i])){pending+=charges.get(chosen[i]);pendingCount++}
    });
    if(fees.length){const last=allocations.get(fees.at(-1));last.amount+=pending;last.count+=pendingCount}
    return rows.map((row,i)=>{
      if(shippingRow(row)){
        const allocation=allocations.get(i);
        if(!allocation.count)return null;
        const amount=allocation.amount;
        return {name:row.name,spec:row.spec||'',qty:row.qty,amount,shippingRow:true};
      }
      const item=chosen[i];
      if(!valid(item))return null;
      return {name:item.name,spec:item.spec||'',qty:item.qty,amount:item.amount+(fees.length?0:charges.get(item))};
    });
  }
  function report(p,items,log){
    globalThis.ssokCloseReport?.();
    globalThis.ssokReportPurchaseId=p.id;
    const rows=p.rows,host=document.createElement('div');
    host.style.cssText='all:initial!important;position:fixed!important;top:14px!important;right:14px!important;z-index:2147483647!important';
    const root=host.attachShadow({mode:'closed'});
    const add=(parent,tag,value='',cls='')=>{
      const node=document.createElement(tag);node.className=cls;node.textContent=value;parent.append(node);return node;
    };
    add(root,'style','section{box-sizing:border-box;width:min(800px,95vw);max-height:88vh;overflow:auto;background:white;border:1px solid #cbd9e5;border-radius:12px;box-shadow:0 8px 28px #0002;padding:16px;color:#17344a;font:13px/1.5 "Malgun Gothic",sans-serif}h2{font-size:18px;margin:0 0 10px}button,select{font:inherit;cursor:pointer;border:1px solid #c3d7e4;border-radius:6px;padding:7px;background:#edf5fa;color:#17344a}button:disabled{opacity:.5;cursor:default}.close{float:right}table{width:100%;border-collapse:collapse;table-layout:fixed}th,td{border-bottom:1px solid #dce6ed;padding:9px 6px;vertical-align:top;overflow-wrap:anywhere}thead{background:#edf4f9}td{font-size:12px}td:nth-child(3),td:nth-child(6){text-align:right;font-weight:bold}td:nth-child(4){border-left:2px solid #c8dce8}select{width:100%;padding:5px;font-size:12px}small{display:block;color:#50677c;margin:4px 0}.totals{display:grid;grid-template-columns:1fr 1fr;background:#f2f7fa;padding:10px;margin:10px 0;font-size:16px;font-weight:bold}.action{display:flex;gap:10px;align-items:center;margin-top:12px}.primary{background:#086864;color:white}.status{margin-top:8px;color:#9e4c15}.saved{color:#086864}');
    const panel=add(root,'section');
    const close=add(panel,'button','닫기','close');close.onclick=()=>host.remove();
    add(panel,'h2','쏙 · 품의와 장바구니');
    const totals=add(panel,'div','','totals'),budget=rows.reduce((sum,r)=>sum+r.amount,0);
    add(totals,'div','품의 '+won(budget));
    const cartTotal=add(totals,'div','장바구니 —');
    const table=add(panel,'table');
    const cols=add(table,'colgroup');
    for(const width of ['30%','6%','14%','30%','6%','14%']){const c=add(cols,'col');c.style.width=width}
    const head=add(table,'thead'),top=add(head,'tr');
    const left=add(top,'th','품의');left.colSpan=3;
    const right=add(top,'th','장바구니 선택');right.colSpan=3;
    const labels=add(head,'tr');
    for(const text of ['품목','수량','금액','품목','수량',rows.some(shippingRow)?'금액':'택배비 포함'])add(labels,'th',text);
    const body=add(table,'tbody');
    const heading=panel.querySelector('h2');
    heading.style.cssText='cursor:move;touch-action:none;user-select:none';
    let drag;
    heading.onpointerdown=e=>{
      if(e.button!==0)return;
      const rect=host.getBoundingClientRect();drag={x:e.clientX,y:e.clientY,left:rect.left,top:rect.top};
      heading.setPointerCapture(e.pointerId);e.preventDefault();
    };
    heading.onpointermove=e=>{
      if(!drag)return;
      const rect=host.getBoundingClientRect();
      const left=Math.max(0,Math.min(innerWidth-rect.width,drag.left+e.clientX-drag.x));
      const top=Math.max(0,Math.min(innerHeight-40,drag.top+e.clientY-drag.y));
      host.style.setProperty('left',left+'px','important');host.style.setProperty('top',top+'px','important');
      host.style.setProperty('right','auto','important');
    };
    heading.onpointerup=heading.onpointercancel=()=>{drag=null};
    const controls=rows.map(row=>{
      const tr=add(body,'tr');
      add(tr,'td',[row.name,row.spec].filter(Boolean).join(' · '));
      add(tr,'td',String(row.qty));add(tr,'td',won(row.amount));
      if(shippingRow(row)){
        const cell=add(tr,'td','배송비 자동 반영');
        return {fee:true,qty:add(tr,'td',String(row.qty)),amount:add(tr,'td','—'),candidates:[],select:{value:'',disabled:true},locate:{}};
      }
      const cell=add(tr,'td'),select=add(cell,'select');select.setAttribute('aria-label',row.name+'에 대응하는 장바구니 상품');
      select.add(new Option('선택 안 함',''));
      const sorted=items.map((item,index)=>({item,index,score:candidateScore(row,item)})).sort((a,b)=>b.score-a.score);
      for(const {item,index} of sorted){
        const name=[item.name,item.spec].filter(Boolean).join(' · ');
        select.add(new Option(name.length>75?name.slice(0,72)+'…':name,String(index)));
      }
      const option=add(cell,'small');
      const recommendations=add(cell,'div');
      recommendations.style.cssText='display:flex;align-items:center;gap:4px;white-space:nowrap;overflow-x:auto;margin-top:4px';
      add(recommendations,'span','상품위치:');
      const locate={};
      const qty=add(tr,'td','—'),amount=add(tr,'td','—');
      const checked=sorted.filter(x=>x.item.checked&&x.score>=.28);
      // Checked products are assigned only when both item and row are unambiguous.
      locate.onclick=()=>{
        const item=items[select.value];
        if(!item?.root.isConnected)return;
        item.root.scrollIntoView({block:'center',behavior:'smooth'});
        item.root.animate([{outline:'3px solid #df8500'},{outline:'none'}],1500);
      };
      
      const candidates=sorted.filter(x=>x.score>=.28).slice(0,5);
      for(const [rank,entry] of candidates.entries()){
        const button=add(recommendations,'button',String(rank+1));
        button.style.cssText='padding:2px 7px;margin:0;flex-shrink:0';
        button.title=[entry.item.name,entry.item.spec].filter(Boolean).join(' · ');
        button.onclick=()=>{applyChoice(controls.findIndex(c=>c.select===select),String(entry.index));locate.onclick()};
      }
      if(!candidates.length)add(recommendations,'small','추천 없음');
      return {select,option,qty,amount,locate,candidates};

    });
    const actions=add(panel,'div','','action'),save=add(actions,'button','확인 · 저장','primary');
    add(actions,'span','선택한 품목만 반영합니다.');
    const status=add(panel,'div','','status');
    const unmatched=add(panel,'div');
    let unmatchedKey='';
    unmatched.setAttribute('aria-label','연결할 품의 항목 선택');
    let saved=false;
    function selection(){
      return controls.map(c=>c.select.value===''?null:items[Number(c.select.value)]);
    }
    function refresh(){
      saved=false;status.textContent='';
      const selected=selection();
      let sum=0,ready=true,selectedCount=0;
      controls.forEach((c,i)=>{
        if(c.fee)return;
        const item=selected[i];
        c.option.textContent=item?.spec||'';
        c.qty.textContent=item?.qty??'—';
        c.amount.textContent=item?.amount==null?'—':item.shipping==null?won(item.amount)+' + 배송비':won(item.amount+item.shipping);
        c.locate.disabled=!item;
        if(!item)return;
        selectedCount++;
        if(!Number.isSafeInteger(item.qty)||item.qty<=0||!Number.isSafeInteger(item.amount)||item.amount<=0||!Number.isSafeInteger(item.shipping)||item.shipping<0)ready=false;
        else sum+=item.amount+item.shipping;
        if(!item?.box.checked)ready=false;
      });
      const complete=controls.every((c,i)=>c.fee||selected[i]&&Number.isSafeInteger(selected[i].qty)&&selected[i].qty>0&&Number.isSafeInteger(selected[i].amount)&&selected[i].amount>0&&Number.isSafeInteger(selected[i].shipping)&&selected[i].shipping>=0);
      const updates=purchaseUpdates(rows,selected);
      sum=updates.reduce((n,x)=>n+(x?.amount||0),0);
      controls.forEach((c,i)=>{if(updates[i])c.amount.textContent=won(updates[i].amount)});
      cartTotal.textContent='장바구니 '+(sum||complete?won(sum):'—');
      const ids=controls.map(c=>c.select.value).filter(v=>v!=='');
      if(selected.some(item=>item&&!item.box.checked))status.textContent='추천 번호로 위치 확인 → 장바구니 체크 → 확인·저장';
      if(ids.length!==new Set(ids).size){ready=false;status.textContent='같은 장바구니 상품이 중복 선택되었습니다.'}
      if(!items.length)status.textContent='장바구니를 읽는 중입니다. 로그인 상태와 상품 표시를 확인하세요.';
      save.disabled=!ready||selectedCount===0;
      controls.forEach(c=>c.linkedValue=c.select.value);
      showUnmatched();
    }
    
    function assignRecommendations(){
      const used=new Set(),assigned=new Set();
      controls.forEach((c,r)=>{
        const index=c.select.value===''?-1:Number(c.select.value);
        if(!c.fee&&index>=0&&items[index]?.box.isConnected&&items[index].box.checked&&!used.has(index)){
          used.add(index);assigned.add(r);
        }else c.select.value='';
      });
      const edges=controls.flatMap((c,r)=>c.candidates.map(entry=>({r,index:entry.index,score:entry.score})))
        .filter(e=>!assigned.has(e.r)&&!used.has(e.index)&&items[e.index]?.box.isConnected&&items[e.index].box.checked&&e.score>=.45);
      for(const edge of edges){
        if(assigned.has(edge.r)||used.has(edge.index))continue;
        // Do not guess between similar items or between multiple possible budget rows.
        if(edges.some(e=>e!==edge&&(e.r===edge.r||e.index===edge.index)&&e.score>edge.score-.12))continue;
        controls[edge.r].select.value=String(edge.index);assigned.add(edge.r);used.add(edge.index);
      }
    }
    function applyChoice(row,value){
      if(saved||row<0||!controls[row]||controls[row].fee)return;
      const c=controls[row],previous=c.linkedValue??'';
      const item=value===''?null:items[Number(value)];
      if(value!==''&&(!item?.box.isConnected||item.box.disabled)){
        c.select.value=previous;status.textContent='장바구니 상품이 변경되었거나 선택할 수 없습니다. 다시 Win+9로 확인하세요.';return;
      }
      c.select.value=value;
      // One shopping-cart product belongs to one budget row.
      controls.forEach((other,i)=>{if(i!==row&&value!==''&&other.select.value===value)other.select.value=''});
      if(previous!==''&&previous!==value&&!controls.some(other=>other.select.value===previous)){
        const old=items[Number(previous)];
        if(old?.box.isConnected&&!old.box.disabled&&old.box.checked)old.box.click();
      }
      if(item&&!item.box.checked)item.box.click();
      refresh();
      setTimeout(sync,200);
    }
    function showUnmatched(){
      const key=items.map((item,i)=>[i,item.box.isConnected,item.box.checked].join(':')).join('|')+';'+controls.map(c=>c.select.value).join(',');
      if(key===unmatchedKey)return;
      unmatchedKey=key;
      unmatched.replaceChildren();
      const linked=new Set(controls.map(c=>c.select.value).filter(v=>v!==''));
      items.forEach((item,index)=>{
        if(!item.box.isConnected||!item.box.checked||linked.has(String(index)))return;
        const line=add(unmatched,'div');line.style.cssText='margin-top:8px;padding:8px;background:#fff7e6;border-radius:6px';
        add(line,'small','장바구니에 체크된 상품: '+[item.name,item.spec].filter(Boolean).join(' · '));
        const select=add(line,'select');select.setAttribute('aria-label',item.name+'의 연결할 품의 항목');
        select.add(new Option('연결할 품의 항목 선택 (연결 전에는 저장에 포함되지 않습니다)',''));
        controls.forEach((c,r)=>{if(!c.fee)select.add(new Option(rows[r].name,String(r)))});
        select.onchange=()=>{if(select.value!=='')applyChoice(Number(select.value),String(index))};
      });
    }
    controls.forEach((c,r)=>{if(!c.fee)c.select.onchange=()=>{applyChoice(r,c.select.value);c.locate.onclick()}});
    assignRecommendations();
    refresh();
    const sync=()=>{
      if(saved)return;
      const live=scan();
      items.forEach(item=>{const current=live.find(x=>x.box===item.box);if(current)Object.assign(item,current)});
      assignRecommendations();
      refresh();
    };
    const onChange=event=>{if(event.target?.matches?.('input[type="checkbox"]'))setTimeout(sync,180)};
    document.addEventListener('change',onChange,true);
    document.addEventListener('click',onChange,true);
    const updateTimer=setInterval(()=>{
      if(host.isConnected)sync();
    },700);

    save.onclick=async()=>{
      if(saved)return;
      const chosen=selection();
      const live=scan();
      for(const item of chosen.filter(Boolean)){
        const current=live.find(x=>x.box===item?.box);
        if(!current||!current.checked||current.name!==item.name||current.spec!==item.spec||current.qty!==item.qty||current.amount!==item.amount||current.shipping!==item.shipping){
          status.textContent='장바구니가 변경되었습니다. 다시 대조해 주세요.';save.disabled=true;return;
        }
      }
      refresh();if(save.disabled)return;
      const updates=purchaseUpdates(rows,chosen);
      save.disabled=true;
      try{
        const result=await chrome.runtime.sendMessage({saveCartSelection:{id:p.id,updates}});
        if(!result?.ok)throw Error(result?.error||'저장하지 못했습니다.');
        saved=true;status.className='status saved';
        status.textContent='저장했습니다. 원래 원인행위에서 Win+9을 누르면 반영됩니다.';
        controls.forEach(c=>c.select.disabled=true);
      }catch(e){status.textContent=e.message;save.disabled=false}
    };
    document.body.append(host);
    if(controls[0]?.candidates.length)setTimeout(()=>controls[0].locate.onclick(),250);
    const timeout=setTimeout(()=>globalThis.ssokCloseReport?.(),Math.max(0,p.expires-Date.now()));
    globalThis.ssokCloseReport=()=>{clearTimeout(timeout);clearInterval(updateTimer);document.removeEventListener('change',onChange,true);document.removeEventListener('click',onChange,true);host.remove()};
    close.onclick=globalThis.ssokCloseReport;
  }
  async function run(p,key){
    if(location.origin!==p.site.origin||location.pathname!==p.site.path||(!p.dashboardOnly&&!document.hasFocus())||document.hidden)
      return '선택한 장바구니 탭을 활성화하세요.';
    globalThis.ssokCloseReport?.();
    globalThis.ssokCartExpires=p.expires;
    const log=[], initial=scan();
    for(const [i,row] of p.rows.entries()){
      if(p.dashboardOnly)break;
      const first=compare(row,p.rows,initial);
      if(!first.ok)continue;
      if(Date.now()>=p.expires||!await chrome.runtime.sendMessage({cartStep:key}))return '작업이 중단되었습니다. 기존 선택을 확인하세요.';
      if(!document.hasFocus()||document.hidden||location.origin!==p.site.origin||location.pathname!==p.site.path)
        return '활성 화면이 변경되어 중단했습니다. 체크 상태를 확인하세요.';
      const live=compare(row,p.rows,scan());
      if(!live.ok||live.item.amount!==first.item.amount){log[i]='상품 정보 변경 · 직접 확인';continue}
      // The only click performed on the site. No buttons, quantity inputs or payment elements.
      live.item.box.click();
      await new Promise(r=>setTimeout(r,320));
      const after=compare(row,p.rows,scan());
      if(!after.item?.checked||after.item.amount!==first.item.amount||after.item.qty!==row.qty){
        log[i]='체크 반영 확인 필요 · 자동 선택 중단';break;
      }
      log[i]='선택 완료';
    }
    const items=scan();
    for(const [i,row] of p.rows.entries()){
      if(p.dashboardOnly)break;
      if(log[i]==='선택 완료'&&compare(row,p.rows,items).why!=='이미 선택됨')log[i]='변경 감지 · 가격과 체크 상태 재확인';
    }
    report(p,items,log);
    return 'SSOK_SHOP_OK';
  }
  return {run,scan,compare};
})();


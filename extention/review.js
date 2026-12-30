function reviewOrder(p){
  if(!p.order)throw Error('주문 상세에서 먼저 Win+9를 누르세요.');
  document.title='쏙 · 원인행위 수정안';
  $('h1').textContent='원인행위 수정안';
  $('main > p').textContent='주문 상품을 원래 품목에 연결하고 수량·단가를 확인하세요. 품명과 규격은 원래 값을 유지하며 직접 수정할 수 있습니다.';
  document.querySelectorAll('section').forEach(el=>el.hidden=true);
  const add=(parent,tag,text='')=>{
    const el=document.createElement(tag);el.textContent=text;parent.append(el);return el;
  };
  const panel=add($('main'),'section');panel.id='review';
  const {items,paid}=p.order;
  const budget=p.rows.reduce((s,r)=>s+r.amount,0);
  add(panel,'h2','기준 '+won(budget)+'   /   결제 '+(paid?won(paid):'직접 확인'));
  add(panel,'p',items.length?'배송비·할인은 자동 배분하지 않습니다. 수량과 단가를 수정해 실제 결제금액에 맞추세요.':'상품 행을 자동으로 읽지 못했습니다. 주문 상세를 대조해 직접 입력하세요.');
  const input=(parent,label,value,type='text')=>{
    const field=add(parent,'label',label+' ');
    field.style.cssText='display:inline-block;margin:5px 12px 5px 0';
    const el=add(field,'input');el.type=type;el.value=value;
    el.style.cssText='width:'+(type==='number'?'122px':'210px')+';padding:6px';
    if(type==='number'){el.min='1';el.step='1'}
    return el;
  };
  const clean=x=>x.normalize('NFKC').replace(/\s/g,'').toLowerCase();
  const controls=p.rows.map((row,index)=>{
    const block=add(panel,'div');block.style.cssText='padding:15px 0;border-top:1px solid #d9e3ec';
    add(block,'b',(index+1)+'. '+row.name+' '+row.spec+' · '+row.qty+'개 · '+won(row.amount));
    const select=add(block,'select');
    select.style.cssText='display:block;width:100%;padding:8px;font:inherit;margin:8px 0';
    select.add(new Option('직접 입력 / 주문 상품 선택',''));
    items.forEach((item,i)=>select.add(new Option((i+1)+'. '+item.name+' '+item.spec+' · '+(item.qty||'?')+'개 · '+(item.amount?won(item.amount):'금액 확인'),String(i))));
    const name=input(block,'품명',row.name),spec=input(block,'규격',row.spec);
    add(block,'br');
    const qty=input(block,'수량',row.qty,'number'),unit=input(block,'단가','','number');
    const amount=add(block,'b');
    const load=()=>{
      const item=items[select.value];
      qty.value=item?.qty||row.qty;
      unit.value=item?.amount&&item.qty&&item.amount%item.qty===0?item.amount/item.qty:'';
    };
    const exact=items.filter(it=>clean(it.name+it.spec)===clean(row.name+row.spec));
    if(exact.length===1){select.value=String(items.indexOf(exact[0]));load()}
    select.onchange=()=>{load();refresh()};
    return {select,name,spec,qty,unit,amount};
  });
  const payment=input(panel,'실제 최종 결제금액 (원)',paid||'','number');
  const total=add(panel,'p');
  const label=add(panel,'label');
  const confirm=add(label,'input');confirm.type='checkbox';
  label.append(' 주문 상세와 품목별 금액, 배송비·할인 및 초과 여부를 직접 확인했습니다.');
  const buttons=add(panel,'footer');
  const cancel=add(buttons,'button','취소하고 종료');
  const apply=add(buttons,'button','원인행위에 반영');apply.className='primary';
  const info=add(panel,'p','저장·결재는 실행하지 않습니다.');info.style.color='#994113';
  const values=()=>controls.map(c=>({name:c.name.value.trim(),spec:c.spec.value.trim(),qty:Number(c.qty.value),unit:Number(c.unit.value)}));
  function refresh(){
    const updates=values(), linked=controls.map(c=>c.select.value).filter(v=>v!=='');
    let sum=0;
    updates.forEach((u,i)=>{
      const v=u.qty*u.unit, excess=v-p.rows[i].amount;
      sum+=v;
      controls[i].amount.textContent=won(v)+(excess>0?' · '+won(excess)+' 초과':'');
      controls[i].amount.style.color=excess>0?'#a23d00':'#086864';
    });
    const diff=sum-Number(payment.value);
    const problem=linked.length!==new Set(linked).size?'동일 주문 상품이 중복 연결되었습니다.':
      updates.some(u=>!u.name||![u.qty,u.unit,u.qty*u.unit].every(v=>Number.isSafeInteger(v)&&v>0))?'품명과 양의 정수 수량·단가를 입력하세요.':
      sum>budget?'기준 총액을 초과했습니다.':!Number(payment.value)?'결제금액을 확인하세요.':
      diff?'결제금액과 '+won(Math.abs(diff))+' 차이가 납니다.':'결제금액과 일치합니다.';
    total.textContent='수정 합계 '+won(sum)+'  /  '+problem;
    apply.disabled=!confirm.checked||problem!=='결제금액과 일치합니다.';
  }
  panel.oninput=e=>{if(e.target!==confirm)confirm.checked=false;refresh()};
  refresh();
  cancel.onclick=async()=>{await current();await chrome.storage.session.remove('purchase');window.close()};
  apply.onclick=async()=>{
    refresh();if(apply.disabled)return;
    apply.disabled=true;cancel.disabled=true;
    try{
      const latest=await current();
      if(latest.tabId!==p.tabId||!latest.order)throw Error('원래 주문을 확인하세요.');
      const job={mode:9,origin:p.origin,check:p.id,source:p.source||{rows:p.rows},apply:{updates:values(),paid:Number(payment.value)}};
      const tab=await chrome.tabs.update(p.tabId,{active:true});
      if(new URL(tab.url).origin!==p.origin)throw Error('원래 탭이 변경되었습니다.');
      await chrome.windows.update(tab.windowId,{focused:true});
      await new Promise(r=>setTimeout(r,350));
      await current();
      const [frame]=await chrome.scripting.executeScript({target:{tabId:p.tabId},world:'MAIN',func:runSSOK,args:[job]});
      if(!frame?.result?.applied)throw Error(typeof frame?.result==='string'?frame.result:'반영 결과를 확인하세요.');
      await chrome.storage.session.remove('purchase');
      await chrome.scripting.executeScript({target:{tabId:p.tabId},func:()=>alert('쏙 · 구매 품목 수정 완료\n저장 전 품목표와 원인행위총액을 확인하세요.')});
      window.close();
    }catch(e){
      info.textContent='반영 확인 필요 · '+e.message;
      const own=await chrome.tabs.getCurrent();
      if(own)await chrome.tabs.update(own.id,{active:true});
      confirm.checked=false;cancel.disabled=false;refresh();
    }
  };
}

function runSSOK(job){
if(location.origin!==job.origin||(!job.preview&&!document.hasFocus())||document.hidden)return "활성 탭을 확인하세요.";

 if(window.__ssokCard&&!window.__ssokCard.done&&window.__ssokCard.deadline>Date.now())return '이미 진행 중입니다.';
 const state={token:job.token,begin:performance.now(),status:'원인행위 화면 확인',deadline:Date.now()+12000};
 const quotePayload=job.quote, found=[], mode=job.mode, quoteGrids=new Set();
 function visit(w){
   try{
     if(w.location.origin!==location.origin)return;
     if(w.nexacro||w.application) probe(w,w.document,w.nexacro);
     for(let i=0;i<w.frames.length;i++)visit(w.frames[i]);
   }catch(e){}
 }
 function probe(window,document,nexacro){
 // Adapted from local card-wonin-helper 1.9.8, Nexacro controls only.
  const PAY = /*PAY*/{ tag: "e교육금고", c1: ["e교육금", "e교육금고"], c1Re: /e교육금/, c2: ["e교육금고(카드)", "e교육금고 (카드)", "카드"], label: "e교육금 / e교육금고(카드)" }/*/PAY*/;
  const LABELS = {
    causeDate:   ['원인행위일자', '원인행위일'],
    confirmDate: ['업무확정일자', '업무확정일', '업무확장일자'],
    inspect:     ['검수여부', '검수'],
    eproc:       ['전자조달구매', '전자조달구매여부', '전자조달'],
    corpCard:    ['법인카드사용', '법인카드사용여부', '법인카드'],
    vendor:      ['거래처명', '거래처', '업체명', '상호명', '상호'],
    cardName:    ['카드명', '카드'],
    kind:        ['유형'],
  };
  const OPT = {
    inspectNo: ['아니오', '아니요', '미검수', 'N'],
    eprocSelf: ['자체', '자체구매'],
    cardYes:   ['예', '사용', 'Y'],
  };
  const DANGER_WORDS = /삭제|취소|결재|상신|반려|초기화/;
  const sleep = async ms => { await new Promise(r=>setTimeout(r,ms)); checkCancel() };
  function cardFocused(){
    if(document.hidden)return false;
    if(document.hasFocus())return true;
    try{return !window.top.document.hidden && window.top.document.hasFocus()}catch{return false}
  }
  function checkCancel(){
    if(state.cancel)throw Error('사용자가 중지했습니다.');
    if(Date.now()>state.deadline)throw Error('브라우저 연결 시간이 초과되었습니다.');
    if(document.hidden&&!state.vendorWait&&!state.paymentWait)throw Error('에듀파인 화면이 숨겨져 자동 처리를 중단했습니다.');
  }
  async function waitFor(fn, timeout, interval) {
    const end = Date.now() + (timeout || 8000);
    while (Date.now() < end) {
      checkCancel();
      let v = null;
      try { v = fn(); } catch (e) { v = null; }
      if (v) return v;
      await sleep(interval || 120);
    }
    return null;
  }
  const norm = (s) => String(s == null ? '' : s).replace(/<[^>]*>/g, '').replace(/[\s*:：·\u00a0()\[\]]/g, '');

  function typeOf(c) {
    if (!c) return '';
    try { return c._type_name || (c.constructor && c.constructor._type_name) || ''; } catch (e) { return ''; }
  }
  function textOf(c) {
    try { return c.text != null ? String(c.text).replace(/<[^>]*>/g, '') : ''; } catch (e) { return ''; }
  }
  function eachColl(coll, fn) {
    if (!coll) return;
    const n = coll.length;
    if (typeof n === 'number') { for (let i = 0; i < n; i++) { try { fn(coll[i]); } catch (e) {} } }
  }
  function domOf(c) {
    try {
      if (c._control_element && c._control_element.handle) return c._control_element.handle;
      if (typeof c.getElement === 'function') { const el = c.getElement(); if (el && el.handle) return el.handle; }
      if (c._unique_id) return document.getElementById(c._unique_id);
    } catch (e) {}
    return null;
  }
  function rectOf(c) {
    const el = domOf(c);
    if (!el) return null;
    const r = el.getBoundingClientRect();
if (r.width <= 0 || r.height <= 0) return null;
    return r;
  }
  function isVisible(c) {
    let p = c;
    try {
      while (p) { if (p.visible === false) return false; p = p.parent; }
    } catch (e) {}
    return !!rectOf(c);
  }
  function isEnabled(c) {
    let p = c;
    // 자기 창(프레임)까지만 확인 \u2014 위에 팝업이 떠서 아래 창이 잠긴 것은 무시
    try { while (p && !/Frame/.test(typeOf(p))) { if (p.enable === false) return false; p = p.parent; } } catch (e) {}
    return c.readonly !== true;
  }

  // ───────── nexacro 폼 수집 ─────────
  function getApp() {
    try { if (window.nexacro && nexacro.getApplication) return nexacro.getApplication(); } catch (e) {}
    return window.application || null;
  }
  function isForm(x) {
    const t = typeOf(x);
    return t === 'Form' || (!!window.nexacro && nexacro.Form && x instanceof nexacro.Form);
  }
  function collectForms() {
    const forms = new Set();
    const seen = new Set();
    function walkForm(fm) {
      if (!fm || forms.has(fm)) return;
      forms.add(fm);
      eachColl(fm.components, (c) => {
        if (!c) return;
        if (c.form && c.form !== fm) walkForm(c.form);
        if (c.tabpages) eachColl(c.tabpages, (tp) => { if (tp && tp.form) walkForm(tp.form); else if (tp && tp.components) walkForm(tp); });
        // 구버전(Div가 곧 폼 역할)
        if (!c.form && c.components && typeOf(c) !== 'Grid' && typeof c.components.length === 'number') walkForm(c);
      });
    }
    function walkFrame(f) {
      if (!f || seen.has(f)) return;
      seen.add(f);
      try { if (f.form) walkForm(f.form); } catch (e) {}
      try { if (f.frame) walkFrame(f.frame); } catch (e) {}
      try { eachColl(f.frames, walkFrame); } catch (e) {}
      try { eachColl(f.all, (x) => { if (x && (x.form || x.frames || x.frame)) walkFrame(x); }); } catch (e) {}
      try { eachColl(f._popupframes, walkFrame); } catch (e) {}
    }
    const app = getApp();
    if (app) {
      try { walkFrame(app.mainframe); } catch (e) {}
      try { eachColl(app.popupframes, walkFrame); } catch (e) {}
    }
    try { if (nexacro.getPopupFrames) eachColl(nexacro.getPopupFrames(), walkFrame); } catch (e) {}
    // DOM 기반 보조 탐색 (팝업 등)
    try {
      document.querySelectorAll('[id$=".form"]').forEach((el) => {
        const le = el._linked_element;
        const c = le && (le.linkedcontrol || le.owner_elem && le.owner_elem.linkedcontrol);
        if (c && isForm(c)) walkForm(c);
      });
    } catch (e) {}
    return Array.from(forms);
  }
  function formVisible(f) {
    try { let p = f; while (p) { if (p.visible === false) return false; p = p.parent; } } catch (e) {}
    return !!rectOf(f);
  }
  function visibleForms() { return collectForms().filter(formVisible); }
  function isAncestor(a, f) {
    let p = f && f.parent;
    while (p) { if (p === a) return true; p = p.parent; }
    return false;
  }
  function isFrame(x) { return /Frame/.test(typeOf(x)); }
  // 폼이 속한 창(프레임)의 최상위 폼
  function rootFormOf(f) {
    let root = f, p = f.parent;
    while (p && !isFrame(p)) { if (isForm(p)) root = p; p = p.parent; }
    return root;
  }
  function scopeFromRoot(root, pool) {
    const all = pool || visibleForms();
    return { root, forms: all.filter((f) => f === root || isAncestor(root, f)), at: Date.now() };
  }
  function compsOf(scope) {
    // 창이 열린 직후에 만든 목록에는 늦게 그려진 안쪽 칸(Div)이 빠져 있을 수 있어, 잠깐마다 다시 모음
    if (scope && scope.root && Date.now() - (scope.at || 0) > 400) {
      try {
        if (formVisible(scope.root)) {
          const all = visibleForms();
          scope.forms = all.filter((f) => f === scope.root || isAncestor(scope.root, f));
        }
      } catch (e) {}
      scope.at = Date.now();
    }
    const out = [];
    scope.forms.forEach((f) => eachColl(f.components, (c) => { if (c && !isForm(c) && isVisible(c)) out.push(c); }));
    return out;
  }
  function alive(scope) { return formVisible(scope.root) && collectForms().includes(scope.root); }
  function frameOf(f) {
    let p = f && f.parent;
    while (p) { if (isFrame(p)) return p; p = p.parent; }
    return null;
  }
  // 주 화면이 아닌 별도 창(팝업)만
  function popupScopes(snap, main) {
    const mf = main ? frameOf(main.root) : null;
    return newScopes(snap).filter((s) => !mf || frameOf(s.root) !== mf);
  }
  function snapshot() { return new Set(visibleForms()); }
  // 스냅샷 이후 새로 나타난 창(팝업)들
  function isChromeForm(f) {
    let id = '';
    try { id = String(f._unique_id || ''); } catch (e) {}
    if (/\.(TopFrame|LeftFrame|QuickFrame|MdiTabFrame)\./.test(id) || /SubHFrameSet\.MainFrame\./.test(id)) return true;
    try {
      const comps = []; eachColl(f.components, (c) => comps.push(c));
      if (comps.length && comps.some((c) => /^grdMega/i.test(c.name || ''))) return true;
    } catch (e) {}
    return false;
  }
  function newScopes(snap) {
    const vis = visibleForms();
    // 상단 메뉴(마우스를 올리면 펼쳐지는 메뉴 grdMega 등)·왼쪽 메뉴·아래 탭은 '새 창'으로 보지 않음
    const fresh = vis.filter((f) => !snap.has(f) && !isChromeForm(f));
    const tops = fresh.filter((f) => !fresh.some((g) => g !== f && isAncestor(g, f)));
    return tops.map((t) => scopeFromRoot(t, vis)).filter((sc) => !sc.forms.some((f) => isChromeForm(f)));
  }
  function idOf(f) { try { return String(f._unique_id || f.name || '?').replace(/^mainframe\./, ''); } catch (e) { return '?'; } }
  // [계약설정]을 누른 뒤 진짜 승낙사항 창(또는 그 앞의 작은 확인창)이 뜰 때까지 기다림
// 잠깐 떴다 사라지는 창(상단 메뉴 펼침, '처리중' 표시 등)은 건너뜀
  async function waitContractWindow(startSnap, ms) {
    const seen = new Set();
    const isReal = (sc) => {
      const c = compsOf(sc);
      if (c.length <= 2) return false;
      if (findVendorOpener(c) || findLabel(c, ['계약일자']) || findButton(c, ['저장']) || findCloseBtn(c)) return true;
      return c.length <= 12 && !!findButton(c, ['확인', '예']);
    };
    return await waitFor(() => {
      const list = newScopes(startSnap);
      list.forEach((sc) => { const id = idOf(sc.root); if (!seen.has(id)) { seen.add(id); log(`  · 새 창 ${id} (칸 ${compsOf(sc).length}개)`); } });
      return list.find(isReal) || null;
    }, ms || 12000, 200);
  }

  // ───────── 찾기 ─────────
  function findLabel(comps, names) {
    let best = null, bestScore = 0;
    const targets = names.map(norm);
    comps.forEach((c) => {
      const t = typeOf(c);
      if (/Grid|Button|Div|Tab/.test(t)) return;
      const tx = norm(textOf(c));
      if (!tx || tx.length > 20) return;
      targets.forEach((n, i) => {
        let s = 0;
        if (tx === n) s = 100 - i;
        else if (tx.startsWith(n)) s = 50 - i;
        if (s > bestScore) { bestScore = s; best = c; }
      });
    });
    return best;
  }
  function findNear(comps, anchor, typeTest) {
    const ar = rectOf(anchor);
    if (!ar) return null;
    const cy = ar.top + ar.height / 2;
    const cand = comps.filter((c) => {
      if (c === anchor || !typeTest(typeOf(c))) return false;
      const r = rectOf(c);
      if (!r) return false;
      const rc = r.top + r.height / 2;
      return Math.abs(rc - cy) <= Math.max(ar.height, r.height) * 0.6 + 4 && r.left >= ar.left + ar.width * 0.5;
    });
    cand.sort((a, b) => rectOf(a).left - rectOf(b).left);
    return cand[0] || null;
  }
  function findButton(comps, texts, opts) {
    const ts = texts.map(norm);
    let list = comps.filter((c) => /Button/.test(typeOf(c)) && ts.includes(norm(textOf(c))));
    if (!list.length) return null;
    // 지정한 글자 순서 우선
    list.sort((a, b) => ts.indexOf(norm(textOf(a))) - ts.indexOf(norm(textOf(b))));
    if (opts && opts.bottomMost) {
      const firstText = norm(textOf(list[0]));
      list = list.filter((c) => norm(textOf(c)) === firstText);
      list.sort((a, b) => rectOf(b).top - rectOf(a).top);
    }
    return list[0];
  }
  function findCloseBtn(comps) {
    return findButton(comps, ['닫기', '창닫기']) ||
      comps.find((c) => /Button/.test(typeOf(c)) && /^btn_?close$/i.test(c.name || '')) || null;
  }
  function lookupDs(c, name) {
    if (!name) return null;
    if (typeof name === 'object') return name;
    name = String(name).replace(/^@/, '');
    let f = c.parent;
    while (f) {
      try {
        if (f[name] && typeof f[name].getRowCount === 'function') return f[name];
        if (f.objects && f.objects[name]) return f.objects[name];
      } catch (e) {}
      f = f.parent;
    }
    return null;
  }
  function innerDs(c) {
    try { if (typeof c.getInnerDataset === 'function') { const d = c.getInnerDataset(); if (d && d.getRowCount) return d; } } catch (e) {}
    return c._innerdataset && c._innerdataset.getRowCount ? c._innerdataset : lookupDs(c, c.innerdataset);
  }
  function gridDs(g) {
    try { if (typeof g.getBindDataset === 'function') { const d = g.getBindDataset(); if (d) return d; } } catch (e) {}
    return g._binddataset && g._binddataset.getRowCount ? g._binddataset : lookupDs(g, g.binddataset);
  }

  // ───────── 이벤트/입력 ─────────
  function fireEv(comp, evName, info) {
    try {
      const ev = comp[evName];
      if (ev && typeof ev.fireEvent === 'function') return ev.fireEvent(comp, info);
    } catch (e) { log(`  (${evName} 처리 중 화면 오류: ${e.message})`, 'warn'); }
    return undefined;
  }
  function mkInfo(Ctor, args, plain) {
    try { if (Ctor) return new Ctor(...args); } catch (e) {}
    return plain;
  }
  function applyBind(comp, v) {
    try { if (typeof comp.applyto_bindSource === 'function') comp.applyto_bindSource('value', v); } catch (e) {}
    try { if (typeof comp.updateToDataset === 'function') comp.updateToDataset(); } catch (e) {}
    // 화면 바인딩(검색조건 데이터셋)에 직접 기록
    try {
      let f = comp.parent;
      while (f) {
        ['binds', '_bind_list', 'binditems'].forEach((k) => {
          eachColl(f[k], (b) => {
            if (!b || b.propid !== 'value') return;
            const cid = String(b.compid || '');
            if (cid !== comp.name && !cid.endsWith('.' + comp.name)) return;
            const ds = lookupDs(comp, b.datasetid);
            if (!ds) return;
            if (ds.getRowCount() === 0 && ds.addRow) ds.addRow();
            const r = ds.rowposition >= 0 ? ds.rowposition : 0;
            if (String(ds.getColumn(r, b.columnid) ?? '') !== String(v)) ds.setColumn(r, b.columnid, v);
          });
        });
        f = f.parent;
      }
    } catch (e) {}
  }
  function domClick(el) {
    if (!el) return false;
    const r = el.getBoundingClientRect();
    const x = r.left + r.width / 2, y = r.top + r.height / 2;
    const t = document.elementFromPoint(x, y) || el;
    const o = { bubbles: true, cancelable: true, view: window, clientX: x, clientY: y, button: 0, pointerId: 1, isPrimary: true };
    ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].forEach((tp) => {
const E = tp.startsWith('pointer') && window.PointerEvent ? PointerEvent : MouseEvent;
      t.dispatchEvent(new E(tp, o));
    });
    return true;
  }
  async function setValue(comp, v) {
    await waitFor(() => isEnabled(comp), 3000);
    const pretext = comp.text, prevalue = comp.value;
    try { if (comp.setFocus) comp.setFocus(); } catch (e) {}
    comp.set_value(v);
    try { if (/Edit/.test(typeOf(comp)) && comp.set_text) comp.set_text(v); } catch (e) {}
    applyBind(comp, v);
    fireEv(comp, 'onchanged', mkInfo(window.nexacro && nexacro.ChangeEventInfo,
      [comp, 'onchanged', pretext, prevalue, comp.text, comp.value],
      { eventid: 'onchanged', fromobject: comp, fromreferenceobject: comp, pretext, prevalue, posttext: comp.text, postvalue: comp.value }));
    await sleep(300);
    return String(comp.value == null ? '' : comp.value);
  }
  // 연결된 데이터(BindItem) 찾기 → [{ds, col}]
  function bindsOf(comp) {
    const out = [];
    let f = comp.parent;
    while (f) {
      const cand = [];
      try { eachColl(f.all, (x) => cand.push(x)); } catch (e) {}
      try { Object.keys(f).forEach((k) => { const x = f[k]; if (x && typeof x === 'object' && 'compid' in x && 'columnid' in x) cand.push(x); }); } catch (e) {}
      ['binds', '_bind_list', 'binditems'].forEach((k) => { try { eachColl(f[k], (x) => cand.push(x)); } catch (e) {} });
      cand.forEach((b) => {
        if (!b || typeof b !== 'object' || !('compid' in b) || !b.columnid) return;
        if ((b.propid || 'value') !== 'value') return;
        const cid = String(b.compid || '');
        if (cid !== comp.name && !cid.endsWith('.' + comp.name)) return;
        const ds = lookupDs(comp, b.datasetid);
        if (ds && !out.some((o) => o.ds === ds && o.col === b.columnid)) out.push({ ds, col: b.columnid, dsName: b.datasetid });
      });
      f = f.parent;
    }
    return out;
  }
  // 키보드로 치는 것처럼 입력칸에 글자 넣기
  async function typeInto(comp, v) {
    await waitFor(() => isEnabled(comp), 3000);
    const pretext = comp.text, prevalue = comp.value;
    try { if (comp.setFocus) comp.setFocus(); } catch (e) {}
    await sleep(60);
    const el = domOf(comp);
    const inp = el && el.querySelector('input,textarea');
    if (inp) {
      try {
        inp.focus();
        const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp), 'value').set;
        setter.call(inp, v);
        inp.dispatchEvent(new InputEvent('input', { bubbles: true, data: v, inputType: 'insertText' }));
        inp.dispatchEvent(new KeyboardEvent('keyup', { bubbles: true, key: 'Process' }));
      } catch (e) {}
    }
    try { comp.set_value(v); } catch (e) {}
    let binds = [];
    try { binds = bindsOf(comp); } catch (e) { log(`  (연결 데이터 확인 생략: ${e.message})`); }
    binds.forEach(({ ds, col }) => {
      try {
        if (ds.getRowCount() === 0) ds.addRow();
        const r = ds.rowposition >= 0 ? ds.rowposition : 0;
        ds.setColumn(r, col, v);
      } catch (e) {}
    });
    try { if (comp.updateToDataset) comp.updateToDataset(); } catch (e) {}
    try { if (comp.value !== v) comp.set_value(v); } catch (e) {}
    fireEv(comp, 'onchanged', mkInfo(window.nexacro && nexacro.ChangeEventInfo,
      [comp, 'onchanged', pretext, prevalue, comp.text, comp.value],
      { eventid: 'onchanged', fromobject: comp, fromreferenceobject: comp, pretext, prevalue, posttext: comp.text, postvalue: comp.value }));
    await sleep(300);
    const bindInfo = binds.map(({ ds, col, dsName }) => { let cur = ''; try { cur = ds.getColumn(ds.rowposition >= 0 ? ds.rowposition : 0, col); } catch (e) {} return `${dsName}.${col}='${cur}'`; }).join(', ');
    return { value: String(comp.value == null ? '' : comp.value), bindInfo: bindInfo || '연결 데이터 없음' };
  }

  function writeBound(comp) {
    applyBind(comp, comp.value);
    try {
      bindsOf(comp).forEach(({ ds, col }) => {
        const r = ds.rowposition >= 0 ? ds.rowposition : 0;
        if (String(ds.getColumn(r, col) ?? '') !== String(comp.value ?? '')) ds.setColumn(r, col, comp.value);
      });
    } catch (e) {}
  }
  // 화면 칸에 보이는 값과 연결된 데이터 값이 다르면 true (예: 거래처를 바꿔 상세내역이 새로 만들어진 경우)
  function boundDiffers(comp) {
    try {
      return bindsOf(comp).some(({ ds, col }) => { const r = ds.rowposition >= 0 ? ds.rowposition : 0; return String(ds.getColumn(r, col) ?? '') !== String(comp.value ?? ''); });
    } catch (e) { return false; }
  }
  async function selectItem(comp, wanted, force) {
    await waitFor(() => isEnabled(comp), 3000);
    const ds = innerDs(comp);
    const ws = wanted.map(norm);
    if (ds) {
      const dcol = comp.datacolumn, n = ds.getRowCount();
      let idx = -1;
      for (const pass of [0, 1]) {
        for (let r = 0; r < n && idx < 0; r++) {
          const tx = norm(ds.getColumn(r, dcol));
          if (pass === 0 ? ws.includes(tx) : ws.some((w) => tx && tx.includes(w))) idx = r;
        }
        if (idx >= 0) break;
      }
      if (idx >= 0) {
        if (comp.index === idx && !force) return true;
        if (comp.index === idx && force) {
          // 화면에는 이미 그 값이 보이지만, 연결된 데이터(상세내역 줄)에는 다른 값이 들어 있을 수 있어 직접 다시 씀
          writeBound(comp);
          fireEv(comp, 'onitemchanged', mkInfo(window.nexacro && nexacro.ItemChangeEventInfo,
            [comp, 'onitemchanged', idx, comp.text, comp.value, idx, comp.text, comp.value],
{ eventid: 'onitemchanged', fromobject: comp, fromreferenceobject: comp, preindex: idx, pretext: comp.text, prevalue: comp.value, postindex: idx, posttext: comp.text, postvalue: comp.value }));
          await sleep(120);
          return true;
        }
        const pi = comp.index, pt = comp.text, pv = comp.value;
        const ok = fireEv(comp, 'canitemchange', mkInfo(window.nexacro && nexacro.ItemChangeEventInfo,
          [comp, 'canitemchange', pi, pt, pv, idx, ds.getColumn(idx, dcol), ds.getColumn(idx, comp.codecolumn)],
          { eventid: 'canitemchange', fromobject: comp, preindex: pi, pretext: pt, prevalue: pv, postindex: idx }));
        if (ok === false) { log('  화면에서 변경을 막았습니다.', 'warn'); return false; }
        comp.set_index(idx);
        writeBound(comp);
        fireEv(comp, 'onitemchanged', mkInfo(window.nexacro && nexacro.ItemChangeEventInfo,
          [comp, 'onitemchanged', pi, pt, pv, idx, comp.text, comp.value],
          { eventid: 'onitemchanged', fromobject: comp, fromreferenceobject: comp, preindex: pi, pretext: pt, prevalue: pv, postindex: idx, posttext: comp.text, postvalue: comp.value }));
        await sleep(120);
        return true;
      }
    }
    // 보조: 화면 글자를 직접 클릭
    const root = domOf(comp);
    if (root) {
      const nodes = Array.from(root.querySelectorAll('*')).filter((el) => ws.includes(norm(el.textContent)) && el.children.length === 0);
      if (nodes.length) { domClick(nodes[0]); await sleep(300); return true; }
    }
    return false;
  }
  async function clickBtn(btn, name) {
    const ok = await waitFor(() => isEnabled(btn), 4000);
    if (!ok) throw new Error(`  [${name}] 버튼이 비활성 상태입니다.`, 'warn');
    checkCancel();
    if(name==='저장')requireValue(cardFocused(),'저장 전 에듀파인 창의 활성 상태를 확인하세요.');
    try {
      if (typeof btn.click === 'function') { btn.click(); await sleep(150); return; }
    } catch (e) { log(`  [${name}] 처리 중 화면 오류: ${e.message}`, 'warn'); return; }
    if (btn.onclick && btn.onclick.fireEvent) {
      fireEv(btn, 'onclick', mkInfo(window.nexacro && nexacro.ClickEventInfo, [btn, 'onclick'], { eventid: 'onclick', fromobject: btn, fromreferenceobject: btn }));
    } else domClick(domOf(btn));
    await sleep(150);
  }
  function pressEnter(comp) {
    const info = { eventid: 'onkeydown', fromobject: comp, fromreferenceobject: comp, keycode: 13, altkey: false, ctrlkey: false, shiftkey: false };
    fireEv(comp, 'onkeydown', info);
    fireEv(comp, 'onkeyup', Object.assign({}, info, { eventid: 'onkeyup' }));
  }

  // ───────── 확인창(예/확인) 자동 처리 ─────────
  function dialogText(scope) {
    return compsOf(scope).filter((c) => !/Button/.test(typeOf(c))).map(textOf).join(' ');
  }
  // ───────── 주 화면 찾기 ─────────
  // 다른 창에 가려지지 않고 실제로 보이는지 (에듀파인 탭이 여러 개일 때)
  function isOnTop(c) {
    const el = domOf(c), r = rectOf(c);
    if (!el || !r) return false;
    const x = Math.min(r.left + Math.min(10, r.width / 2), window.innerWidth - 1);
    const y = Math.min(r.top + r.height / 2, window.innerHeight - 1);
    if (x < 0 || y < 0) return false;
    const hit = document.elementFromPoint(x, y);
    if (!hit) return false;
    if (el.contains(hit)) return true;
    // 우리 막대·안내가 위에 있는 경우는 가려진 것으로 보지 않음
    return !!(/^ccw-host/.test(hit.id || '') || (hit.closest && hit.closest('#ccw-host, #ccw-host2')));
  }
  function findMainScope() {
    const vis = visibleForms();
    let fallback = null;
    const seen = new Set();
    for (const f of vis) {
      const comps = [];
      eachColl(f.components, (c) => { if (c && !isForm(c) && isVisible(c)) comps.push(c); });
      const lb = findLabel(comps, LABELS.causeDate);
      if (!lb) continue;
      const root = rootFormOf(f);
      if (seen.has(root)) continue;
      seen.add(root);
      const sc = scopeFromRoot(root, vis);
      // '원인행위목록' 검색칸에도 '원인행위일자'가 있어서, 작성 화면에만 있는 '업무확정일자'가 있어야 인정
      if (!findLabel(compsOf(sc), LABELS.confirmDate)) continue;
      if (isOnTop(lb)) return sc;
      if (!fallback) fallback = sc;
    }
    return fallback;
  }
  function need(v, what) {
    if (!v) throw new Error(`${what}을(를) 화면에서 찾지 못했습니다.`);
    return v;
  }

  // ───────── 단계별 작업 ─────────
  async function setRadio(comps, labels, wanted, name) {
    const lb = need(findLabel(comps, labels), `'${name}' 항목`);
    const ctl = need(findNear(comps, lb, (t) => /Radio|Combo|CheckBox|ListBox/.test(t)), `'${name}' 선택칸`);
    const ok = await selectItem(ctl, wanted);
    if (ok) log(`\u2713 ${name}: ${wanted[0]}`, 'ok');
    else throw new Error(`'${name}'에서 '${wanted[0]}'을(를) 찾지 못했습니다.`);
  }

  function gridsWithRows(comps) {
    return comps.filter((c) => /Grid/.test(typeOf(c))).filter((g) => { const d = gridDs(g); return d && d.getRowCount() > 0; });
  }
  function isVendorSearch(scope) {
    const c = compsOf(scope);
    const lb = findLabel(c, ['거래처명']);
    return !!(lb && norm(textOf(lb)) === '거래처명' && findButton(c, ['조회']) && c.some((x) => /Grid/.test(typeOf(x))));
}
  function dumpScope(sc, tag) {
    try {
      const cc = compsOf(sc);
      const pick = (re) => cc.filter((c) => re.test(typeOf(c))).map((c) => `${(c.name || '')}${textOf(c).trim() ? '"' + textOf(c).trim().slice(0, 10) + '"' : ''}`).slice(0, 25).join(' ');
      log(`  [${tag}] 칸 ${cc.length}개 · 글자: ${pick(/Static/)}`, 'warn');
      log(`  [${tag}] 입력칸: ${pick(/Edit/)} · 버튼: ${pick(/Button/)} · 표: ${pick(/Grid/)}`, 'warn');
    } catch (e) {}
  }
  // 거래처명 입력칸 찾기 (여러 방법)
  function findVendorEdit(cc) {
    const edits = cc.filter((c) => /^(Edit|MaskEdit)$/.test(typeOf(c)));
    let lb = findLabel(cc, ['거래처명']);
    if (!lb) lb = cc.find((c) => /Static/.test(typeOf(c)) && norm(textOf(c)).includes('거래처명') && norm(textOf(c)).length < 10);
    let e = lb && findNear(cc, lb, (t) => /^(Edit|MaskEdit)$/.test(t));
    if (!e) e = edits.find((c) => /bcnc.*nm|cust.*nm|vndr.*nm|entrps.*nm/i.test(c.name || ''));
    return e || null;
  }
  // 창이 다 그려질 때까지(칸 수가 더 이상 늘지 않을 때까지) 기다림
  async function waitSettled(sc, ms) {
    let last = -1, stable = 0;
    const end = Date.now() + (ms || 4000);
    while (Date.now() < end) {
      const n = compsOf(sc).length;
      if (n === last && n > 0) { if (++stable >= 2) return; } else stable = 0;
      last = n;
      await sleep(150);
    }
  }
  function findVendorOpener(comps) {
    const lb = findLabel(comps, LABELS.vendor);
    let b = lb ? findNear(comps, lb, (t) => /Button/.test(t)) : null;
    if (!b) b = findButton(comps, ['거래처검색', '거래처조회', '검색', '조회', '거래처']);
    // 글자 없는 돋보기 버튼: 이름(btnBcnc 등) 또는 거래처 입력칸 바로 옆
    if (!b) b = comps.find((c) => /Button/.test(typeOf(c)) && /bcnc|cust|vndr|entrps/i.test(c.name || '') && !/clear|del|init|reset/i.test(c.name || '')) || null;
    if (!b) {
      const ed = comps.find((c) => /Edit/.test(typeOf(c)) && /bcnc|cust|vndr|entrps/i.test(c.name || ''));
      if (ed) b = findNear(comps, ed, (t) => /Button/.test(t));
    }
    return b;
  }
  async function openVendorSearch(cs, startSnap, main, readFav) {
    if (isVendorSearch(cs)) return cs;
    // 승낙사항 창이 다 그려질 때까지 최대 6초 기다리며 [검색] 버튼 찾기
    let opener = await waitFor(() => findVendorOpener(compsOf(cs)), 6000, 200);
    if (!opener) {
      for (const s of popupScopes(startSnap, main)) {
        if (s.root === cs.root) continue;
        const o = findVendorOpener(compsOf(s));
        if (o) { opener = o; break; }
      }
    }
    if (!opener) {
      log('  승낙사항 창에서 [검색] 버튼을 찾지 못했습니다.', 'warn');
      dumpScope(cs, '승낙사항 창');
      popupScopes(startSnap, main).forEach((s, i) => { if (s.root !== cs.root) dumpScope(s, `열린 창 ${i + 1}`); });
      return null;
    }
    const snap = snapshot();
    await clickBtn(opener, textOf(opener) || '검색');
    let found = await waitFor(() =>
      newScopes(snap).find((x) => compsOf(x).length > 5) ||
      popupScopes(startSnap, main).find((x) => x.root !== cs.root && isVendorSearch(x)), 10000);
    if (!found) { log('  거래처검색 창이 열리지 않았습니다.', 'warn'); return null; }
    await waitSettled(found, 3000);
    const better = newScopes(snap).find(isVendorSearch);
    if (better) found = better;
    log('\u2713 거래처검색 창 열림', 'ok');
    // 즐겨찾기는 \u22ef → [즐겨찾기 다시 불러오기] 때만 읽음 ([입력] 중에는 탭을 오가지 않음)

    return found;
  }
  function refreshScope(sc) { return scopeFromRoot(sc.root); }

  // 탭 바꾸기 (예: 기본정보 / 수령인정보) → 바꿨으면 true
  async function showTab(scope, names) {
    const ws = names.map(norm);
    for (const t of compsOf(scope)) {
      if (!/Tab/.test(typeOf(t)) || !t.tabpages) continue;
      let idx = -1;
      for (let i = 0; i < (t.tabpages.length || 0); i++) {
        try { if (ws.includes(norm(t.tabpages[i].text))) { idx = i; break; } } catch (e) {}
      }
      if (idx < 0) continue;
      if (t.tabindex === idx) return false;
      const pre = t.tabindex;
      const ok = fireEv(t, 'canchange', { eventid: 'canchange', fromobject: t, fromreferenceobject: t, preindex: pre, postindex: idx });
      if (ok === false) { log(`  '${names[0]}' 탭으로 바꾸는 것을 화면에서 막았습니다.`, 'warn'); return false; }
      try { t.set_tabindex(idx); } catch (e) {}
      if (t.tabindex !== idx) {
        // 보조: 탭 글자를 직접 클릭
        const root = domOf(t);
        const node = root && Array.from(root.querySelectorAll('*')).find((el) => el.children.length === 0 && ws.includes(norm(el.textContent)));
        if (node) domClick(node);
      } else {
        fireEv(t, 'onchanged', { eventid: 'onchanged', fromobject: t, fromreferenceobject: t, preindex: pre, postindex: idx });
      }
      await sleep(500);
      log(`  '${names[0]}' 탭으로 이동`);
      return true;
    }
    return false;
  }

  // ───────── 기타 유형: 기타내역 \u203a 수령인명 ─────────
  function gridHeadCell(grid, words) {
    let n = 0;
    try { n = grid.getCellCount('head'); } catch (e) { return -1; }
    const ws = words.map(norm);
    const heads = [];
    for (let i = 0; i < n; i++) { let h = ''; try { h = norm(grid.getCellProperty('head', i, 'text')); } catch (e) {} heads.push(h); }
    let i = heads.findIndex((h) => ws.includes(h));
    if (i < 0) i = heads.findIndex((h) => ws.some((w) => h.includes(w)));
    return i;
  }
  function gridBindCol(grid, cell) {
    try { return String(grid.getCellProperty('body', cell, 'text') || '').replace(/^bind:/, ''); } catch (e) { return ''; }
  }
  const comboText = (c) => { try { return String(c.text || ''); } catch (e) { return ''; } };
async function setPayMethodIn(main, lb, again, config = PAY, guard = () => true) {
    const rowCombos = () => {
      const ar = rectOf(lb);
      if (!ar) return [];
      const cy = ar.top + ar.height / 2;
      return compsOf(main).filter((c) => /Combo/.test(typeOf(c)) && rectOf(c) && rectOf(c).left > ar.left &&
        Math.abs(rectOf(c).top + rectOf(c).height / 2 - cy) < Math.max(ar.height, rectOf(c).height) * 0.6 + 4)
        .sort((a, b) => rectOf(a).left - rectOf(b).left);
    };
    let [c1, c2] = rowCombos();
    if (!c1) throw Error("지급방법 확인 실패");
    const stale = boundDiffers(c1) || (c2 && boundDiffers(c2));
    // '다시 확인' 때 이미 맞으면 건드리지 않음 (첫 칸을 다시 고르면 둘째 칸이 '선택'으로 풀렸다가 다시 들어가는 깜빡임이 생김)
    if (again && !stale && c2 && config.c1.map(norm).includes(norm(comboText(c1))) && config.c2.map(norm).includes(norm(comboText(c2)))) {
      log(`\u2713 지급방법 그대로 맞음: ${comboText(c1)} / ${comboText(c2)}`, 'ok');
      return;
    }
    if (stale) log('  지급방법 칸에 보이는 값과 실제 상세내역 값이 달라 다시 넣습니다.');
    // 화면에 이미 같은 값이 보여도 건너뛰지 않음: 거래처를 바꿔 [입력]을 다시 하면 상세내역이 기본값(e교육금고)으로
    // 새로 만들어지는데 칸 표시는 예전 값 그대로 남는 경우가 있어, 두 칸 모두 매번 다시 넣는다.
    let snap = snapshot();
    {
      await waitFor(() => { const d = innerDs(c1); return d && d.getRowCount() > 0; }, 3000);
      requireValue(guard()&&isOnTop(c1),'지급방법 설정 중 화면이 변경되었습니다.');
      requireValue(await selectItem(c1,config.c1,true),"e교육금 설정 실패");
      await handleDialogs(snap, 1500);
    }
    // 두 번째 칸은 첫 칸을 고른 뒤 목록이 바뀌므로 다시 찾고 목록이 채워질 때까지 기다림
    await waitFor(() => { [c1, c2] = rowCombos(); const d = c2 && innerDs(c2); return d && d.getRowCount() > 0 && Array.from({ length: d.getRowCount() }, (_, r) => String(d.getColumn(r, c2.datacolumn) || '')).some((x) => config.c2.map(norm).includes(norm(x))); }, 4000);
    if (!c2) throw Error("상세 지급방법 확인 실패");
    snap = snapshot();
    requireValue(guard()&&isOnTop(c2),'지급방법 설정 중 화면이 변경되었습니다.');
    requireValue(await selectItem(c2,config.c2,true),"상세 지급방법 설정 실패");
    await handleDialogs(snap, 2000);
    await sleep(300);
    [c1, c2] = rowCombos();
    requireValue(c1 && c2 && config.c1.map(norm).includes(norm(comboText(c1))) && config.c2.map(norm).includes(norm(comboText(c2))) && !boundDiffers(c1) && !boundDiffers(c2),"지급방법 검증 실패");

  }
  function findSummaryBox(main = findMainScope()) {
    if (!main) return null;
    const mc = compsOf(main);
    const lb = findLabel(mc, ['개요']);
    return mc.find(c=>c.name==='txtareaCnsulSumrCn') || (lb && findNear(mc, lb, (t) => /TextArea/.test(t))) || mc.find((c) => /TextArea/.test(typeOf(c)) && /sumr|smry|summary/i.test(c.name || '')) || null;
  }






// Win+2/7. Runs in the selected K-에듀파인 frame only.
function requireValue(x,msg){if(!x) throw Error(msg);return x}
function money(x){
  const s=String(x??'').replace(/[원\u20a9\s]/g,'');
  if(!/^(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.0+)?$/.test(s))return NaN;
  const n=Number(s.replace(/,/g,''));return Number.isSafeInteger(n)?n:NaN
}
function inspect(budget,prices){
  if(budget.some(x=>norm(x).includes('비품구입비'))||prices.some(x=>money(x)>=500000))return true;
  requireValue(budget.length&&budget.every(x=>/[가-힣]/.test(x)),'산출내역 원가통계비목 확인 필요 · '+budget.filter(Boolean).length+'/'+budget.length+'행');
  requireValue(prices.length&&prices.every(x=>money(x)>=0),'품목 단가 확인 필요 · '+prices.filter(x=>money(x)>=0).length+'/'+prices.length+'행');
  return false
}
const amountRE=/((?:(?:총\s*)?(?:소\s*요\s*)?(?:예\s*상|예\s*산)\s*금\s*액|총\s*소\s*요\s*예\s*산|총\s*소\s*요\s*금\s*액|총\s*금\s*액|총\s*액|계\s*약\s*금\s*액|임\s*차\s*비|용\s*역\s*비|소\s*요\s*금\s*액|소\s*요\s*예\s*산|예\s*산\s*액|사\s*업\s*예\s*산|예\s*상\s*금\s*액|추\s*정\s*금\s*액|지\s*급\s*금\s*액|출\s*장\s*비|강\s*사\s*비|협\s*의\s*회\s*비|소\s*요\s*경\s*비|예\s*상\s*단\s*가|금\s*액|비\s*용|예\s*산)[ \t:：·-]*)(?:총\s*)?(?:일?금\s*)?[\d,]+(?:[ \t]*(?:원|월|일|개월|개|명|회|식)?[ \t]*[*×xX÷/+=-][ \t]*[\d,]+)*\s*(?:원(?:[ \t]*\([금영일이삼사오육칠팔구십백천만억조경\s]+원정?\))*|[ \t]*\([금영일이삼사오육칠팔구십백천만억조경\s]+원정?\))/g;
function summary(text,n){
  requireValue(n>0&&Number.isSafeInteger(n),'총액 오류');
  requireValue([...text.matchAll(amountRE)].length===1,'개요에서 총금액·소요예산 등 금액 항목 한 곳을 확인해 주세요.');
  const result=text.replace(amountRE,()=> '금액: 금'+n.toLocaleString('en-US')+'원');
  const tail=result.match(/(?:^|\r?\n)[ \t]*붙[ \t]*임[ :：\t][\s\S]*?끝[ \t]*\.[\s]*$/);
  if(tail)requireValue(!/끝\s*\.[\s\S]*\S[\s\S]*끝\s*\./.test(tail[0]),'붙임 범위를 확인해 주세요.');
  return (tail?result.slice(0,tail.index):result).trimEnd()
}
function log(){}
function step(s){state.status=s}
function field(sc,labels,re){
  const cc=compsOf(sc),lb=findLabel(cc,labels);
  return (labels===LABELS.corpCard&&cc.find(c=>c.name==='rdoCprCardUse'))||lb&&findNear(cc,lb,t=>re.test(t))
}
function budgetParent(g,d,r){
  if(r+1>=d.getRowCount())return false;
  const deeper=(a,b)=>a!=null&&b!=null&&String(a).trim()!==''&&String(b).trim()!==''&&Number(b)>Number(a);
  try{if(deeper(g.getTreeLevel(r),g.getTreeLevel(r+1)))return true}catch{}
  for(let i=0;i<g.getCellCount('body');i++){
    const k=String(g.getCellProperty('body',i,'treelevel')||'').match(/^bind:(.+)$/i);
    if(k&&deeper(d.getColumn(r,k[1]),d.getColumn(r+1,k[1])))return true;
  }
  return false;
}
function values(sc,names){
  const out=[];
  for(const g of compsOf(sc).filter(c=>/Grid/.test(typeOf(c)))){
    const d=gridDs(g);if(!d)continue;
    for(let i=0;i<g.getCellCount('head');i++){
      if(!names.map(norm).includes(norm(g.getCellProperty('head',i,'text'))))continue;
      const col=g.getCellProperty('head',i,'col')??i;
      const cells=Array.from({length:g.getCellCount('body')},(_,j)=>j).filter(j=>
        String(g.getCellProperty('body',j,'col')??j)===String(col));
      if(cells.length!==1)continue;
      const j=cells[0],key=gridBindCol(g,j);
      for(let r=0;r<d.getRowCount();r++){
        const display=g.getCellText?.(r,j);
        const value=String(display??d.getColumn(r,key)??'').trim();
        if(!value&&names.includes('원가통계비목')&&budgetParent(g,d,r))continue;
        out.push(value)
      }
    }
  }
  if(!out.length && !names.includes('단가')){
    const lb=findLabel(compsOf(sc),names); const f=lb&&names.map(norm).includes(norm(textOf(lb)))&&field(sc,names,/^(Edit|Combo|MaskEdit)$/);
    if(f)out.push(String(f.text||f.value||'').trim())
  }
  return out
}
function inspection(sc){
  return inspect(values(sc,['원가통계비목','원가통계비목명']),values(sc,['단가','단가(원)','구매단가']))
}
function total(sc){
  const f=sc.__ssokTotalField||compsOf(sc).find(c=>c.name==='mskCaatAmt'&&isOnTop(c))||field(sc,['원인행위총액','총원인행위액','총원인행위금액','원인행위총금액'],/Edit/)||
    compsOf(sc).find(c=>/caatamt/i.test(c.name||'')&&/Edit/.test(typeOf(c)));
  const el=f&&domOf(f);
    const input=el?.matches?.('input')?el:el?.querySelector?.('input');
    const n=money(f?.value??input?.value??f?.text);
  if(f?.text && Number.isFinite(money(f.text)))requireValue(money(f.text)===n,'표시 총액과 데이터가 다릅니다.');
  requireValue(n>0,'원인행위총액이 0원이거나 읽을 수 없습니다. 기본정보 화면을 확인하세요.');
  return n
}
function selected(sc,labels,options){
  const f=field(sc,labels,/Radio|Combo|CheckBox|ListBox/);
return f&&!boundDiffers(f)&&[f.value,f.text].some(v=>options.map(norm).includes(norm(v)))
}
async function choose(sc,labels,options){
  checkCancel();
  if(!selected(sc,labels,options)){const radio=labels===LABELS.corpCard&&compsOf(sc).find(c=>c.name==='rdoCprCardUse');if(radio)await selectItem(radio,options);else await setRadio(compsOf(sc),labels,options,labels[0]);}
  requireValue(selected(sc,labels,options),labels[0]+' 반영 실패')
}
async function handleDialogs(snap){
  await sleep(150);
  for(const dialog of newScopes(snap)){
    const msg=dialogText(dialog);
    if(/오류|실패|취소|삭제|결재|상신/.test(msg))throw Error('알림창을 확인해 주세요.');
    if(/저장되었습니다|저장하시겠습니까|저장하시겠습니|저장 완료/.test(msg)){
      const ok=findButton(compsOf(dialog),['예','확인']);
      if(ok)await clickBtn(ok,'확인')
    }
  }
}
async function partners(main,expected){
  const read=()=>{
    const sc=refreshScope(main);
    const vendors=values(sc,['거래처명','거래처','업체명']);
    const recipients=values(sc,['수령인명','수령인','수령인성명']);
    if(!vendors.length||!recipients.length||[...vendors,...recipients].some(x=>!x||/^(선택|미지정|-)$/.test(x)))return null;
    if(expected&&!vendors.some(x=>norm(x)===norm(expected)))return null;
    return JSON.stringify([vendors,recipients])
  };
  let data=read();
  if(!data){
    await showTab(refreshScope(main),['거래처정보','수령인정보']);
    data=await waitFor(read,1800)
  }
  return requireValue(data,'거래처 또는 수령인 반영을 확인할 수 없습니다. 거래처정보를 확인하세요.')
}
// 거래처 등록·조회는 사용자가 진행한다. 대기 중에는 화면을 변경하지 않는다.
function contractVendor(cs){
  const cc=compsOf(cs);
  const exact=cc.filter(c=>c.name==='edtCntrctBcnc');
  const box=exact.length===1?exact[0]:exact.length?null:findVendorEdit(cc);
  if(!box)return '';
  const v=String(box.value??'').trim()||String(box.text??'').trim();
  return /^(?:선택|검색|거래처명|상호|-)$/.test(v)?'':v;
}
function contractSave(cs){
  const cc=compsOf(cs);
  const list=cc.filter(c=>typeOf(c)==='Button'&&norm(textOf(c))==='저장');
  if(list.length!==1)return null;
  if(cc.some(c=>c.name==='edtCntrctBcnc')&&list[0].name!=='btnAuthR02')return null;
  return list[0];
}
async function saveChosen(main,cs,name,vendor,validDate){
  const save=contractSave(cs);
  requireValue(save,'승낙사항 저장 버튼을 한 개로 확인하지 못했습니다.');
  requireValue(await waitFor(()=>isEnabled(save)&&isOnTop(save),3000,100),'승낙사항 저장 버튼이 비활성 또는 가려진 상태입니다.');
  checkCancel();
  requireValue(cardFocused()&&alive(cs)&&alive(main)&&validDate()&&name&&name===vendor()&&save===contractSave(cs)&&isOnTop(save),'상호 또는 계약 화면이 변경되어 저장하지 않았습니다.');
  step('거래처 선택 확인 · 승낙사항 저장 중');
  const saved=snapshot();
  requireValue(typeof save.click==='function','승낙사항 저장 버튼을 실행할 수 없습니다.');
  save.click();
  return saved;
}
async function waitVendorChoice(main,cs,search,snap,vendor,before){
  const end=Date.now()+20*60*1000;
  const handlers=[];
  let decision='',confirmedAt=0,closedAt=0;
  const record=kind=>{
    if(decision==='cancel')return;
    decision=kind;
    confirmedAt=kind==='ok'?Date.now():0
  };
  const buttons=compsOf(search).filter(c=>typeOf(c)==='Button');
  for(const btn of buttons){
    const label=norm(textOf(btn)||btn.tooltiptext||btn.accessibilitylabel||'');
    const kind=['확인','선택','선택확인','선택완료','거래처선택'].includes(label)?'ok':
      ['닫기','취소'].includes(label)?'cancel':'';
    if(!kind)continue;
    const onClick=()=>record(kind);
    const el=domOf(btn);
    if(el?.addEventListener){
      el.addEventListener('click',onClick,true);
      handlers.push(()=>el.removeEventListener('click',onClick,true))
    }
    if(btn.addEventHandler&&btn.removeEventHandler){
      try{
        btn.addEventHandler('onclick',onClick,search.root);
        handlers.push(()=>btn.removeEventHandler('onclick',onClick,search.root))
      }catch{}
    }
  }
  for(const grid of compsOf(search).filter(c=>typeOf(c)==='Grid')){
    if(grid.addEventHandler&&grid.removeEventHandler){
      const pick=(_,ev)=>{if(ev&&ev.row>=0)record('ok')};
      try{
        grid.addEventHandler('oncelldblclick',pick,search.root);
        handlers.push(()=>grid.removeEventHandler('oncelldblclick',pick,search.root));
      }catch{}
    }
    const el=domOf(grid);
    const double=e=>{if(e.isTrusted&&e.target?.closest?.('[id*=".body."]'))record('ok')};
    el?.addEventListener?.('dblclick',double,true);
    handlers.push(()=>el?.removeEventListener?.('dblclick',double,true));
  }
  const onKey=e=>{if(e.key==='Escape'&&alive(search))record('cancel')};
  document.addEventListener?.('keydown',onKey,true);
  state.vendorWait=true;
  try{
    step('거래처를 직접 검색 또는 신규 등록 후 선택하고 확인을 누르세요. (최대 20분)');
    while(Date.now()<end){
      checkCancel();
      if(alive(search)){
        closedAt=0;
        await sleep(120);
        continue
      }
      if(!closedAt)closedAt=Date.now();
      if(!cardFocused()){
        step('에듀파인 창으로 돌아오면 거래처 선택 결과를 확인합니다.');
        await sleep(250);
        continue
      }
      requireValue(alive(cs)&&alive(main),'SSOK_PAUSED');
      if(newScopes(snap).some(s=>s.root!==cs.root)){
        step('신규 등록 또는 추가 창을 마치고 승낙사항으로 돌아오세요.');
        await sleep(250);
        continue
      }
      if(decision==='cancel')throw Error('SSOK_PAUSED');
      step('선택한 거래처의 상호 반영 확인 중');
      const name=vendor();
      const confirmed=decision==='ok'&&Math.abs(closedAt-confirmedAt)<5000;
      if(name&&(name!==before||confirmed)){
        await sleep(200);
        if(!cardFocused()||vendor()!==name||alive(search))continue;
        if(decision==='cancel')break;
        return name
      }
      if(Date.now()-closedAt>=6000)throw Error(name?'기존 상호와 같아 선택 확인이 필요합니다. 자동 저장하지 않았습니다.':'승낙사항 상호가 비어 있어 저장하지 않았습니다.');
      await sleep(120)
    }
    throw Error(Date.now()>=end?'거래처 선택 시간이 20분을 초과했습니다.':'거래처 선택을 취소하여 저장하지 않았습니다.')
  }finally{
    state.vendorWait=false;
    document.removeEventListener?.('keydown',onKey,true);
    for(const off of handlers){try{off()}catch{}}
  }
}
function receiptCards(){
  const forms=visibleForms();
  const contracts=forms.map(f=>scopeFromRoot(f,forms)).filter(s=>{
    const save=contractSave(s);
    return compsOf(s).some(c=>c.name==='edtCntrctBcnc')&&save&&isOnTop(save);
  });
  if(!job.preview&&contracts.length===1){
    const cs=contracts[0];
    const mains=[...new Set(forms.map(rootFormOf))].map(f=>scopeFromRoot(f,forms)).filter(s=>
      compsOf(s).some(c=>/Button/.test(typeOf(c))&&norm(textOf(c))==='계약설정'));
    if(mains.length===1){found.push(()=>startCard(mains[0],cs));return;}
  }
  if(job.preview){
    for(const f of forms){
      const sc=scopeFromRoot(f,forms);
      if(!compsOf(sc).some(c=>c.name==='edtCntrctBcnc'))continue;
      const btn=contractSave(sc);
      if(btn&&isOnTop(btn))state.contract='승낙사항 · 상호 '+(contractVendor(sc)?'확인':'빈칸')+' · 저장 버튼 '+(isEnabled(btn)?'활성':'비활성');
    }
  }
  for(const root of new Set(forms.map(rootFormOf))){
    const sc=scopeFromRoot(root,forms), cc=compsOf(sc);
    const buttons=cc.filter(c=>/Button/.test(typeOf(c))&&norm(textOf(c))==='계약설정');
    const controls=[LABELS.inspect,LABELS.eproc].map(names=>{
      const label=findLabel(cc,names);
      return label&&findNear(cc,label,t=>/Radio|Combo|CheckBox|ListBox/.test(t));
    });
    const missing=[];
    if(buttons.length!==1)missing.push('계약설정 '+buttons.length+'개');
    else if(!isEnabled(buttons[0]))missing.push('계약설정 비활성');
    if(!controls[0])missing.push('검수여부 선택칸');
    if(!controls[1])missing.push('전자조달구매 선택칸');
    if(controls[0]&&controls[0]===controls[1])missing.push('선택칸 구분');
    const score=Number(!!buttons.length)+controls.filter(Boolean).length;
    if(score>(state.best??-1)){state.best=score;state.reason=missing.join(', ')}
    if(missing.length)continue;
    state.candidates=(state.candidates||0)+1;
    const button=buttons[0], el=domOf(button);
    const front=()=>{
      if(!el||el.ownerDocument!==document||document.hidden||!isOnTop(button))return false;
      let w=window;
      while(w!==w.top){
        const frame=w.frameElement;
        if(!frame)return false;
        const r=frame.getBoundingClientRect();
        if(w.parent.document.elementFromPoint(r.left+r.width/2,r.top+r.height/2)!==frame)return false;
        w=w.parent;
      }
      return controls.some(c=>isOnTop(c));
    };
    if(!front()){
      state.reason='계약설정과 검수여부 또는 전자조달구매 선택칸이 보이도록 화면을 조정하세요';
      continue;
    }
    if(!state.seenButtons)state.seenButtons=new Set();
    if(state.seenButtons.has(el))continue;
    state.seenButtons.add(el);
    if(job.preview){
      try{
        const b=values(sc,['원가통계비목','원가통계비목명']),p=values(sc,['단가','단가(원)','구매단가']);
        state.detail='비목 '+b.length+'행 · 단가 '+p.length+'행 · 검수 '+(inspect(b,p)?'예':'아니요');
      }catch(e){state.detail=e.message}
    }
    found.push(()=>{
      if(!front()||!cardFocused()||!alive(sc)||!isEnabled(buttons[0])||!isVisible(buttons[0]))
        return Promise.reject(Error('원인행위 화면이 변경되었습니다.'));
      return startCard(sc);
    });
  }
}
async function startCard(main,resume){
  if(!resume){
    await showTab(refreshScope(main),['기본정보']);
    await sleep(350);
    main=refreshScope(main);
    const opts=inspection(main)?['예','Y']:OPT.inspectNo;
    await choose(main,LABELS.inspect,opts);
    await choose(main,LABELS.eproc,OPT.eprocSelf);
  }
  const snap=snapshot();
  if(!resume)await clickBtn(need(findButton(compsOf(main),['계약설정','계약 설정']),'계약설정'),'계약설정');
  const cs=resume||need(await waitContractWindow(snap),'승낙사항');
  await waitSettled(cs,2000);
  const today=new Date(Date.now()+9*3600000).toISOString().slice(0,10).replace(/-/g,'');
  const date=need(field(cs,['계약일자','계약일'],/Calendar|MaskEdit|Edit/),'계약일자');
  const validDate=()=>String(date.value).replace(/\D/g,'').slice(0,8)===today;
  if(!validDate())await setValue(date,today);
  requireValue(validDate(),'계약일자 반영 실패');
  const vendor=()=>contractVendor(cs);
  const before=vendor();
  const search=resume&&before?null:need(await openVendorSearch(cs,snap,main),'거래처 검색');
  if(search){requireValue(isVendorSearch(search),'거래처 검색창 확인 실패');
  findVendorEdit(compsOf(search))?.setFocus?.();}
  const name=search?await waitVendorChoice(main,cs,search,snap,vendor,before):before;
  const saved=await saveChosen(main,cs,name,vendor,validDate);
  let success=false;
  const handled=new Map();
  for(let i=0;i<200&&alive(cs);i++){
    checkCancel();
    for(const dlg of visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c)))){
      const message=compsOf(dlg).find(c=>c.name==='txtMsgContent'&&isOnTop(c));
      const msg=norm(message?.value??message?.text??'');
      if(/실패|오류|삭제|취소|상신|결재/.test(msg))throw Error('승낙사항 저장 메시지를 확인하세요.');
      const complete=/저장(되었|됐|완료)|정상적으로처리되었/.test(msg);
      const prompt=/^(알림|확인)?(승낙사항(물품)?을?)?저장하시겠습니까[?？]?$/.test(msg);
      if(complete)success=true;
      if(complete||prompt){
        const ok=compsOf(dlg).find(c=>c.name==='btnOk'&&isOnTop(c)&&isEnabled(c));
        if(ok&&handled.get(ok)!==msg){
          requireValue(cardFocused()&&isOnTop(ok)&&(!prompt||(validDate()&&name===vendor())),'승낙사항 저장 확인창을 확인하세요.');
          handled.set(ok,msg);
          await clickBtn(ok,'확인')
        }
      }
    }
    if(success&&!visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c))).length)break;
    await sleep(150)
  }
  if(!success)return '승낙사항 저장 버튼을 눌렀습니다. 저장 결과를 직접 확인하세요.';
  return '승낙사항 저장 완료. '+(alive(cs)?'확인 후 직접 닫고 ':'')+'수량·단가 수정 후 Win+3을 누르세요.';
}
function itemGrid(sc){
  const grids=gridsWithRows(compsOf(sc)).filter(g=>['수량','단가','품명'].every(h=>gridHeadCell(g,[h])>=0));
  const preferred=grids.filter(g=>g.name==='grdInfo');
  return preferred.length===1?preferred[0]:grids.length===1?grids[0]:null;
}
function cardCell(g,labels){
  const heads=Array.from({length:g.getCellCount('head')},(_,i)=>i).filter(i=>labels.includes(norm(g.getCellProperty('head',i,'text'))));
  if(heads.length!==1)return -1;
  const col=g.getCellProperty('head',heads[0],'col')??heads[0];
  const cells=Array.from({length:g.getCellCount('body')},(_,i)=>i).filter(i=>String(g.getCellProperty('body',i,'col')??i)===String(col));
  return cells.length===1?cells[0]:-1;
}
function stageButton(sc,labels){
  const bs=compsOf(sc).filter(c=>typeOf(c)==='Button'&&labels.includes(norm(textOf(c)))&&isEnabled(c)&&isOnTop(c));
  return bs.length===1?bs[0]:null;
}
function cardUsage(sc){
  const grids=compsOf(sc).filter(c=>typeOf(c)==='Grid'&&cardCell(c,['승인금액'])>=0&&cardCell(c,['거래처명','거래처'])>=0);
  if(grids.length!==1)return null;
  const g=grids[0],d=gridDs(g);
  if(!d)return null;
  const amount=cardCell(g,['승인금액']),vendor=cardCell(g,['거래처명','거래처']);
  const value=(r,i)=>String(g.getCellText?.(r,i)||d.getColumn(r,gridBindCol(g,i))||'').trim();
  const rows=Array.from({length:d.getRowCount()},(_,r)=>({name:value(r,vendor),amount:value(r,amount),r}));
  return {g,d,rows,amount};
}
function firstCardEntry(ds,nameCol,codeCol){
  if(!ds||!nameCol||!codeCol)return null;
  for(let i=0;i<ds.getRowCount();i++){
    const name=String(ds.getColumn(i,nameCol)??'').trim(),code=ds.getColumn(i,codeCol);
    if(name&&!/^(선택|전체|카드선택|카드명선택|선택하세요)$/.test(norm(name).replace(/[-.]/g,''))&&String(code??'').trim())return {name,code,i};
  }
  return null;
}
function cardPicker(sc){
  const cc=compsOf(sc),lb=findLabel(cc,['카드명']);
  const combo=lb&&findNear(cc,lb,t=>t==='Combo');
  if(combo){
    const ds=innerDs(combo),entry=firstCardEntry(ds,combo.datacolumn,combo.codecolumn);
    if(!entry)return null;
    return {valid:()=>Number(combo.index)===entry.i&&String(combo.value)===String(entry.code)&&!boundDiffers(combo),
      apply:async()=>{requireValue(await selectItem(combo,[entry.name]),'첫 번째 카드 선택 실패')}};
  }
  const grids=gridsWithRows(cc).filter(g=>cardCell(g,['카드명','카드'])>=0);
  if(grids.length!==1)return null;
  const g=grids[0],d=gridDs(g),cell=cardCell(g,['카드명','카드']);
  const prop=k=>g.getCellProperty('body',cell,k);
  const key=gridBindCol(g,cell),entry=firstCardEntry(lookupDs(g,prop('combodataset')),prop('combodatacol'),prop('combocodecol'));
  if(!entry||!key||d.getRowCount()!==1)return null;
  return {valid:()=>String(d.getColumn(0,key))===String(entry.code),apply:async()=>{
    const prevalue=d.getColumn(0,key);
    d.set_rowposition(0);
    d.setColumn(0,key,entry.code);
    fireEv(g,'oncloseup',{eventid:'oncloseup',fromobject:g,fromreferenceobject:g,row:0,cell,col:prop('col'),prevalue,postvalue:entry.code,value:entry.code,preindex:-1,postindex:entry.i});
    await sleep(250)
  }};
}
async function registerCard(main,n,unchanged,snap,top,importOnly=false){
  step('법인카드 등록 창 확인');
  const opened=()=>{
    const windows=newScopes(snap).filter(s=>findButton(compsOf(s),['거래처가져오기']));
    return windows.length===1?windows[0]:null
  };
  await sleep(350);
  requireValue(cardFocused()&&(opened()||top())&&unchanged(),'금액·개요·카드 설정을 확인하세요.');
  if(!opened()){
    const reg=await waitFor(()=>{
      const cc=compsOf(refreshScope(main)),label=findLabel(cc,LABELS.corpCard);
      const a=label&&rectOf(label);
      if(!a)return null;
      const buttons=cc.filter(c=>{
        if(typeOf(c)!=='Button'||!['등록','카드등록','법인카드등록'].includes(norm(textOf(c)))||!isEnabled(c)||!isOnTop(c))return false;
        const b=rectOf(c);
        return b&&Math.abs(b.top+b.height/2-a.top-a.height/2)<Math.max(a.height,b.height)*0.6+4;
      });
      return buttons.length===1?buttons[0]:null
    },2500);
    if(!opened()){
      requireValue(reg&&top()&&unchanged()&&cardFocused(),'법인카드 등록 버튼 또는 금액을 확인하세요.');
      await clickBtn(reg,'카드등록');
    }
  }
  const ps=need(await waitFor(opened,6000),'법인카드 등록 창');
  await waitSettled(ps,2000);
  const active=()=>{checkCancel();requireValue(cardFocused()&&alive(ps)&&unchanged(),'카드 창 또는 원인행위 금액이 변경되었습니다.')};
  const usage=()=>cardUsage(refreshScope(ps));
  const hasRows=u=>u.rows.some(row=>row.name||(row.amount&&money(row.amount)!==0));
  const initial=need(await waitFor(usage,3000),'승인금액과 거래처명 표');
  requireValue(!hasRows(initial),'기존 법인카드 사용내역이 있어 중복으로 가져오지 않았습니다. 내역을 확인하세요.');
  const picker=need(await waitFor(()=>cardPicker(refreshScope(ps)),4000),'카드명 첫 번째 항목');
  active();
  if(!picker.valid())await picker.apply();
  requireValue(picker.valid(),'첫 번째 카드 반영 실패');
  if(importOnly){
    const saved=snapshot();
    active();
    await clickBtn(need(stageButton(refreshScope(ps),['저장']),'카드 저장 버튼'),'저장');
    let success=false;
    const handled=new Map();
    for(let i=0;i<200;i++){
      checkCancel();
      requireValue(cardFocused()&&alive(main),'원인행위 화면을 확인하세요.');
      for(const dlg of visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c)))){
        const message=compsOf(dlg).find(c=>c.name==='txtMsgContent'&&isOnTop(c));
        const msg=norm(message?.value??message?.text??'');
        const done=/저장(되었|됐|완료)|정상적으로처리되었/.test(msg);
        const prompt=/^(확인|알림)?(법인카드사용내역을?)?저장하시겠습니까[?？]?$/.test(msg);
        requireValue((done||prompt)&&!/삭제|초과|오류|실패|결재|상신|취소/.test(msg),'카드 저장 알림을 직접 확인하세요.');
        const ok=compsOf(dlg).find(c=>c.name==='btnOk'&&isEnabled(c)&&isOnTop(c));
        if(ok&&handled.get(ok)!==msg){handled.set(ok,msg);await clickBtn(ok,'확인')}
        if(done)success=true;
      }
      if(success&&!visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c))).length)break;
      await sleep(150);
    }
    requireValue(success,'카드 저장 완료를 확인하지 못했습니다.');
    const getImport=()=>stageButton(refreshScope(main),['거래처가져오기'])||(alive(ps)&&stageButton(refreshScope(ps),['거래처가져오기']));
    let button=await waitFor(getImport,1500);
    if(!button&&alive(ps)){
      await clickBtn(need(stageButton(refreshScope(ps),['닫기','창닫기']),'카드 창 닫기'),'닫기');
    }
    if(!button)await showTab(refreshScope(main),['거래처정보','수령인정보']);
    button=need(await waitFor(getImport,3500),'거래처가져오기 버튼');
    checkCancel();
    requireValue(cardFocused()&&alive(main),'현재 원인행위 화면을 확인하세요.');
    await clickBtn(button,'거래처가져오기');
    const importedUsage=need(await waitFor(()=>{
      const u=alive(ps)&&cardUsage(refreshScope(ps));
      return u&&u.rows.length&&u.rows.every(x=>x.name&&money(x.amount)>0)&&u.rows.reduce((sum,x)=>sum+money(x.amount),0)===n?u:null;
    },5000),'가져온 거래처와 카드 승인금액 합계');
    {
    const saved=snapshot();
    requireValue(alive(ps)&&cardFocused(),'법인카드사용내역 저장 창을 확인하세요.');
    await clickBtn(need(stageButton(refreshScope(ps),['저장']),'카드 저장 버튼'),'저장');
    let success=false;
    const handled=new Map();
    for(let i=0;i<200;i++){
      checkCancel();
      requireValue(cardFocused()&&alive(main),'원인행위 화면을 확인하세요.');
      for(const dlg of visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c)))){
        const message=compsOf(dlg).find(c=>c.name==='txtMsgContent'&&isOnTop(c));
        const msg=norm(message?.value??message?.text??'');
        const done=/저장(되었|됐|완료)|정상적으로처리되었/.test(msg);
        const prompt=/^(확인|알림)?(법인카드사용내역을?)?저장하시겠습니까[?？]?$/.test(msg);
        requireValue((done||prompt)&&!/삭제|초과|오류|실패|결재|상신|취소/.test(msg),'카드 저장 알림을 직접 확인하세요.');
        const ok=compsOf(dlg).find(c=>c.name==='btnOk'&&isEnabled(c)&&isOnTop(c));
        if(ok&&handled.get(ok)!==msg){handled.set(ok,msg);await clickBtn(ok,'확인')}
        if(done)success=true;
      }
      if(success&&!visibleForms().map(f=>scopeFromRoot(f)).filter(sc=>compsOf(sc).some(c=>c.name==='txtMsgContent'&&isOnTop(c))).length)break;
      await sleep(150);
    }
    requireValue(success,'카드 저장 완료를 확인하지 못했습니다.');
    }

    return [];
  }
  const get=need(await waitFor(()=>stageButton(refreshScope(ps),['거래처가져오기']),3500),'거래처가져오기 버튼');
  active();
  requireValue(!hasRows(usage()),'이미 카드 사용내역이 있습니다. 중복 추가를 중단했습니다.');
  step('법인카드 거래처 가져오기');
  await clickBtn(get,'거래처가져오기');
  const u=need(await waitFor(()=>{const v=usage();return v&&v.rows.some(x=>x.name)?v:null},4500),'가져온 거래처');
  active();
  const rows=u.rows.filter(x=>x.name);
  requireValue(rows.length===u.rows.length&&rows.every(x=>!['선택','미지정','-'].includes(x.name)),'카드 사용내역의 거래처를 확인하세요.');
  if(importOnly)return rows.map(x=>x.name);
  const valid=()=>{
    const v=usage();
    return v&&v.rows.length===rows.length&&v.rows.every((x,i)=>x.name===rows[i].name&&money(x.amount)>0)&&v.rows.reduce((a,x)=>a+money(x.amount),0)===n&&picker.valid();
  };
  requireValue(await waitFor(valid,2000),'카드 승인금액 합계와 원인행위총액 또는 카드명이 다릅니다.');
  active();
  const save=need(stageButton(refreshScope(ps),['저장']),'카드 저장 버튼'),saved=snapshot();
  step('법인카드 사용내역 저장');
  await clickBtn(save,'저장');
  const seen=new Set();
  let success=false;
  for(let i=0;i<60;i++){
    checkCancel();
    requireValue(cardFocused()&&unchanged(),'카드 저장 결과를 직접 확인하세요.');
    const dialogs=newScopes(saved);
    for(const dlg of dialogs){
      const msg=norm(dialogText(dlg));
      if(!msg)continue;
      const done=/저장(되었|됐|완료)|정상적으로처리되었/.test(msg);
      const prompt=/^(확인|알림)?(법인카드사용내역을?)?저장하시겠습니까[?？]?$/.test(msg);
      requireValue((done||prompt)&&!/삭제|초과|오류|실패|결재|상신|취소/.test(msg),'카드 저장 알림 내용을 직접 확인하세요.');
      const yes=stageButton(dlg,['예','확인']);
      if(yes&&!seen.has(yes)){
        if(prompt)requireValue(valid(),'승인금액 변경 감지');
        seen.add(yes);
        await clickBtn(yes,'확인');
      }
      if(done)success=true;
    }
    if(!dialogs.length&&!alive(ps))break;
    if(success&&!dialogs.length&&alive(ps)){
      await clickBtn(need(stageButton(refreshScope(ps),['닫기','창닫기']),'카드 창 닫기'),'닫기');
      break
    }
    await sleep(150);
  }
  requireValue(await waitFor(()=>!alive(ps),2000),'카드 저장 완료를 확인할 수 없습니다.');
  requireValue(success,'카드 저장 완료 메시지를 확인하지 못했습니다. 저장 상태를 직접 확인하세요.');
  return rows.map(x=>x.name);
}
function finishScopes(){
  const forms=visibleForms();
  for(const root of new Set(forms.map(rootFormOf))){
    const sc=scopeFromRoot(root,forms),cc=compsOf(sc);
    const box=findSummaryBox(sc);
    const card=field(sc,LABELS.corpCard,/Radio|Combo|CheckBox|ListBox/);
    if(!box||!card||!itemGrid(sc))continue;
    const top=()=>cardFocused()&&alive(sc)&&compsOf(refreshScope(sc)).some(c=>isOnTop(c)&&(/Grid|TextArea/.test(typeOf(c))));
    if(!top())continue;
    if(!state.boxes)state.boxes=new Set();
    const el=domOf(box)||box;
    if(state.boxes.has(el))continue;
    state.boxes.add(el);
    found.push(()=>finishCard(sc,box,top));
  }
}
function isCardMall(name){
  const value=String(name??'').replace(/주식회사|유한책임회사|유한회사|㈜|\(주\)/g,'').replace(/[\s()（）]/g,'').toLowerCase();
  return /^(11번가|십일번가|지마켓|지마켓글로벌|g마켓|gmarket|gmarketglobal)$/.test(value);
}
function currentVendorNames(main){
  const names=values(refreshScope(main),['거래처명','거래처','업체명','상호명','상호']);
  for(const form of collectForms().filter(f=>f===main.root||isAncestor(main.root,f))){
    eachColl(form.components,g=>{
      if(typeOf(g)!=='Grid')return;
      const cell=cardCell(g,['거래처명','거래처','업체명','상호명','상호']),ds=gridDs(g);
      if(cell<0||!ds)return;
      const key=gridBindCol(g,cell);if(!key)return;
      for(let row=0;row<ds.getRowCount();row++){
        const value=String(g.getCellText?.(row,cell)??ds.getColumn(row,key)??'').trim();
        if(value)names.push(value);
      }
    });
  }
  return [...new Set(names.filter(Boolean))];
}
async function choosePaymentType(){
  const host=document.createElement('div');host.id='ssok-payment-choice';
  host.style.cssText='position:fixed;inset:0;z-index:2147483647;background:#0004;display:flex;align-items:center;justify-content:center';
  const panel=document.createElement('section');panel.setAttribute('role','dialog');panel.setAttribute('aria-modal','true');
  panel.setAttribute('aria-label','지급 방식 선택');panel.tabIndex=-1;
  panel.style.cssText='width:min(640px,92vw);box-sizing:border-box;background:white;border:1px solid #b8cdda;border-radius:16px;padding:32px;box-shadow:0 8px 30px #0003;color:#17344a;font:16px Malgun Gothic,sans-serif;text-align:center';
  const title=document.createElement('p');title.textContent='법인카드 / 세금계산서 선택';title.style.cssText='margin:0 0 24px;font-size:24px;font-weight:bold';panel.append(title);
  const buttons=document.createElement('div');buttons.style.cssText='display:flex;gap:16px;justify-content:center';panel.append(buttons);
  let choice='';
  for(const [value,label] of [['card','법인카드'],['invoice','세금계산서'],['cancel','취소']]){
    const button=document.createElement('button');button.type='button';button.textContent=label;
    button.style.cssText=value==='cancel'?'display:block;margin:22px auto 0;padding:8px 20px;border:1px solid #cbd6dd;border-radius:6px;background:#f1f4f7;color:#17344a;font:16px Malgun Gothic;cursor:pointer':
      'flex:1;min-height:112px;border:0;border-radius:12px;color:white;background:'+(value==='card'?'#12648d':'#087a68')+';font:bold 28px Malgun Gothic,sans-serif;cursor:pointer';
    button.onclick=e=>{if(e.isTrusted)choice=value};(value==='cancel'?panel:buttons).append(button);
  }
  host.append(panel);document.body.append(host);panel.focus();
  state.paymentWait=true;
  try{
    step('법인카드 / 세금계산서를 선택하세요.');
    requireValue(await waitFor(()=>choice,10*60*1000,120),'지급 방식 선택 시간이 초과되었습니다.');
    return choice;
  }finally{state.paymentWait=false;host.remove()}
}
async function invoiceVendorTab(main){
  const sc=refreshScope(main);
  for(const tab of compsOf(sc)){
    if(typeOf(tab)!=='Tab'||!tab.tabpages)continue;
    const index=Array.from(tab.tabpages).findIndex(page=>norm(page.text)==='거래처정보');
    if(index<0)continue;
    if(Number(tab.tabindex)===index)return;
    const element=domOf(tab);
    const node=element&&Array.from(element.querySelectorAll('*')).find(el=>el.children.length===0&&norm(el.textContent)==='거래처정보');
    if(node){
      // Use the page's normal tab event once; do not also synthesize onchanged.
      requireValue(cardFocused()&&alive(main),'거래처정보 이동 전 문서가 바뀌었습니다.');
      domClick(node);
      requireValue(await waitFor(()=>Number(tab.tabindex)===index,4000),'거래처정보 탭 전환 결과를 확인하세요.');
      return;
    }
  }
  await showTab(sc,['거래처정보']);
}
function invoiceVendorSelection(main){
  const matches=[];
  for(const grid of gridsWithRows(compsOf(refreshScope(main)))){
    const col=gridHeadCell(grid,['거래처명','거래처','업체명']);
    if(col<0||!isOnTop(grid))continue;
    const ds=gridDs(grid),count=ds.getRowCount();
    const row=Number.isInteger(ds.rowposition)&&ds.rowposition>=0?ds.rowposition:count===1?0:-1;
    if(row<0||row>=count)continue;
    const key=gridBindCol(grid,col);
    const name=String(grid.getCellText?.(row,col)||key&&ds.getColumn(row,key)||'').trim();
    if(name&&!/^(선택|미지정|-)$/.test(name))matches.push({grid,ds,row,name,count});
  }
  return matches.length===1?matches[0]:null;
}
async function finishInvoice(main,unchanged){
  requireValue(unchanged(),'문서 또는 개요 금액이 변경되었습니다.');
  requireValue(!selected(refreshScope(main),LABELS.corpCard,OPT.cardYes),'법인카드 사용이 예입니다. 아니요로 변경한 뒤 세금계산서를 선택하세요.');
  step('거래처정보 탭 조회 및 선택 행 확인 중');
  await invoiceVendorTab(main);
  let last=null,stableAt=0;
  const vendor=need(await waitFor(()=>{
    requireValue(cardFocused()&&alive(main)&&unchanged(),'문서 또는 화면이 변경되었습니다.');
    const current=invoiceVendorSelection(main);
    if(!current){last=null;return null}
    if(!last||last.ds!==current.ds||last.row!==current.row||last.name!==current.name||last.count!==current.count){last=current;stableAt=Date.now();return null}
    return Date.now()-stableAt>=600?current:null;
  },15000),'거래처 조회·선택 상태를 확인하지 못했습니다. 거래처정보에서 해당 행이 표시되고 선택되어 있는지 확인하세요.');
  if(vendor.ds.rowposition!==vendor.row){
    requireValue(vendor.count===1&&typeof vendor.ds.set_rowposition==='function','거래처 행을 직접 선택하세요.');
    vendor.ds.set_rowposition(vendor.row);
  }
  const active=()=>{
    const current=invoiceVendorSelection(main);
    return cardFocused()&&alive(main)&&unchanged()&&current&&current.ds===vendor.ds&&current.row===vendor.row&&current.name===vendor.name&&current.count===vendor.count&&vendor.ds.rowposition===vendor.row;
  };
  requireValue(await waitFor(()=>{
    if(!active())return false;
    const recipient=compsOf(refreshScope(main)).find(c=>c.name==='editRlPymnt');
    return recipient&&norm(recipient.value??recipient.text)===norm(vendor.name);
  },8000),'선택한 거래처의 실지급처 상세정보가 준비되지 않았습니다. 지급방법은 변경하지 않았습니다.');
  const payment=need(await waitFor(()=>findLabel(compsOf(refreshScope(main)),['지급방법']),4000),'지급방법');
  const config={c1:PAY.c1,c2:['e교육금고(계좌이체)','e교육금고 (계좌이체)']};
  step('e교육금고 계좌이체 설정 중');
  await setPayMethodIn(refreshScope(main),payment,true,config,active);
  requireValue(active(),'지급방법 설정 중 문서가 변경되었습니다.');
  const proof=need(await waitFor(()=>field(refreshScope(main),['증빙구분','증빙종류'],/Combo|Radio|ListBox/),3000),'증빙구분');
  requireValue(isEnabled(proof)&&isOnTop(proof),'증빙구분 선택칸을 확인하세요.');
  requireValue(await selectItem(proof,['세금계산서'],true),'세금계산서 설정 실패');
  await sleep(200);
  requireValue(active()&&norm(proof.text)==='세금계산서'&&!boundDiffers(proof),'증빙구분 반영을 확인하세요.');
  return 'SSOK_CARD_IMPORTED';
}
async function finishCard(main,box,top){
  await showTab(refreshScope(main),['기본정보']);
  await sleep(350);
  requireValue(top()&&isEnabled(box),'기본정보의 개요 입력칸을 확인하세요.');
  const grid=itemGrid(main);
  requireValue(grid,'물품내역 표를 확인하세요.');
  if(grid.isEditorShow?.()&&typeof grid.updateToDataset==='function')requireValue(grid.updateToDataset()!==false,'수량과 단가를 확정한 뒤 다시 실행하세요.');
  box.setFocus?.();
  await sleep(400);
  requireValue(top(),'원인행위 화면이 변경되었습니다.');
  const amountField=await waitFor(()=>compsOf(refreshScope(main)).find(c=>c.name==='mskCaatAmt'&&isOnTop(c)),5000);
  requireValue(amountField,'기본정보의 원인행위총액 칸이 표시되지 않았습니다.');
  main.__ssokTotalField=amountField;
  const n=total(main);
  const same=()=>top()&&findSummaryBox(refreshScope(main))===box&&total(main)===n;
  await sleep(250);
  requireValue(same(),'총액 계산이 끝난 뒤 다시 실행하세요.');
  const original=String(box.value??'');
  step('원인행위총액 '+n.toLocaleString('ko-KR')+'원 · 개요 정리 중');
  state.input=summary(original,n);
  requireValue(await waitFor(()=>state.output,30000),'Win+F2 문서 정리 실패');
  const result=state.output.replace(/(\(금[영일이삼사오육칠팔구십백천만억조경\s]+원)정\)/g,(_,amount)=>amount+')');
  delete state.output;
  const amounts=[...result.matchAll(amountRE)];
  requireValue(amounts.length===1&&money(amounts[0][0].match(/[\d,]+/)[0])===n,'개요 금액 불일치');
  requireValue(same()&&box.value===original,'문서 또는 금액 변경 감지');
  if(original!==result)await typeInto(box,result);
  const verified=()=>String(box.value).replace(/\r/g,'')===result.replace(/\r/g,'')&&!boundDiffers(box);
  requireValue(same()&&verified(),'개요 또는 총액 확인 필요');
  const paymentType=currentVendorNames(main).some(isCardMall)?'card':await choosePaymentType();
  if(paymentType==='cancel')return 'SSOK_CARD_IMPORTED';
  requireValue(same()&&verified(),'지급 방식 선택 중 문서 또는 총액이 변경되었습니다.');
  if(paymentType==='invoice')return finishInvoice(main,()=>alive(main)&&verified()&&money(amountField.value)===n);
  step('법인카드 사용 설정 중');
  // 사용 여부를 바꾸는 즉시 등록 창이 열리는 경우도 감지한다.
  const beforeCard = snapshot();
  await choose(refreshScope(main),LABELS.corpCard,OPT.cardYes);
  const unchanged=()=>alive(main)&&findSummaryBox(refreshScope(main))===box&&verified()
    &&money(amountField.value)===n&&selected(refreshScope(main),LABELS.corpCard,OPT.cardYes);
  await registerCard(main,n,unchanged,beforeCard,top,true);
  return 'SSOK_CARD_IMPORTED';
}
// Win+4: Verify settings before requesting approval.
function receiptApprovalActions(){
  const actions=[],roots=new Set(visibleForms().map(rootFormOf));
  for(const root of roots){
    const sc=scopeFromRoot(root),cc=compsOf(sc);
    // Restrict the request to the receipt detail form, never a list or an unrelated approval dialog.
    const labels=cc.map(c=>norm(textOf(c)));
    const request=cc.filter(c=>typeOf(c)==='Button'&&norm(textOf(c))==='결재요청'&&isEnabled(c)&&isOnTop(c));
    if(request.length===1&&labels.includes('원인행위번호')&&labels.includes('개요')&&labels.includes('계약구분'))
      actions.push(()=>requestReceiptApproval(sc,request[0]));
  }
  return actions;
}
async function requestReceiptApproval(sc,button){
  requireValue(alive(sc)&&cardFocused()&&isOnTop(button),'품의접수 화면을 확인하세요.');
  const before=snapshot();
  step('품의접수 결재요청');
  await clickBtn(button,'결재요청');
  const dialog=need(await waitFor(()=>{
    const dialogs=newScopes(before);
    return dialogs.length===1?dialogs[0]:null;
  },10000),'결재요청 확인창');
  // Read leaf message controls; form/container text may repeat the title and prompt.
  const messages=compsOf(dialog).filter(c=>/^(Static|Edit|TextArea)$/.test(typeOf(c)))
    .map(c=>textOf(c).replace(/<[^>]*>/g,'').replace(/\s/g,'')).filter(Boolean);
  const requestPrompt=/^(?:알림|확인)?(?:결재를?요청|결재요청을)하시겠습니까[?？]?$/;
  requireValue(messages.some(t=>requestPrompt.test(t))&&messages.every(t=>requestPrompt.test(t)||/^(확인|알림|[?？])$/.test(t)),
    '결재요청 확인창 내용을 직접 확인하세요.');
  const ok=need(findButton(compsOf(dialog),['확인','예']),'결재요청 확인 버튼');
  requireValue(cardFocused()&&alive(dialog)&&isEnabled(ok),'결재요청 확인창이 바뀌었습니다.');
  // Hand native-window waiting to AutoHotkey immediately after the authorized confirmation.
  ok.click();
  return 'SSOK_PREPARE_DRAFT';
}
function approvalActions(){
  const actions=[],roots=new Set(visibleForms().map(rootFormOf));
  for(const root of roots){
    const sc=scopeFromRoot(root),cc=compsOf(sc);
    const pub=cc.filter(c=>approvalOptions(c).some(x=>norm(x)==='부분공개'));
    const line=approvalLine(cc);
    if(pub.length===1&&line)actions.push(()=>applyApproval(sc,pub[0],line));
  }
  return actions
}
function approvalOptions(c){
  if(!/^(Radio|Combo|ListBox)$/.test(typeOf(c)))return [];
  const d=innerDs(c);
  if(!d||!c.datacolumn)return [];
  return Array.from({length:d.getRowCount()},(_,r)=>String(d.getColumn(r,c.datacolumn)??'').trim())
}
function approvalLine(cc){
  const names=['결재선','결재선명','개인결재선','나의결재선','자주쓰는결재선','결재선선택','즐겨찾기결재선','결재경로','결재선지정','결재선불러오기'];
  const labels=cc.filter(c=>names.includes(norm(textOf(c)))&&/Static/.test(typeOf(c)));
  const list=new Set(labels.map(l=>findNear(cc,l,t=>/^(Combo|ListBox)$/.test(t))).filter(Boolean));
  for(const c of cc)if(/^(Combo|ListBox)$/.test(typeOf(c))&&/aprvline|sanctnline|apprline|aprvroute/i.test(c.name||''))list.add(c);
  if(list.size===1)return [...list][0];
  if(!list.size){
    const btn=cc.filter(c=>typeOf(c)==='Button'&&names.includes(norm(textOf(c))));
    if(btn.length===1)return btn[0]
  }
}
function firstPrincipal(items){
  const i=items.findIndex(x=>!/^[-=]*(?:선택|선택하세요|결재선선택|선택없음|결재선없음)?[-=]*$/.test(norm(x)));
  requireValue(i>=0&&/교장/.test(norm(items[i]))&&!/전결제외|교장제외|교장미포함|교장없음|교장대결/.test(norm(items[i])),
    '첫 번째 결재선이 교장인지 확인할 수 없습니다. 직접 선택하세요.');
  return i
}
function isReason(s,n){
  const m=String(s).replace(/[\s[(<]/g,'').match(/^(?:비공개사유)?(?:제)?([67])(?:호|[.)-]|$)/);
  return m&&Number(m[1])===n
}
function marked(c){
  if(typeof c.isChecked==='function')return !!c.isChecked();
  if(c.truevalue!=null&&String(c.value)===String(c.truevalue))return true;
  if(c.falsevalue!=null&&String(c.value)===String(c.falsevalue))return false;
  if(/^(true|1|y)$/i.test(String(c.value)))return true;
  if(/^(false|0|n)$/i.test(String(c.value)))return false;
  throw Error('공개 사유 체크 상태 확인 실패')
}
async function applyApproval(sc,pub,line){
  const active=()=>{checkCancel();requireValue(alive(sc)&&cardFocused(),'결재 화면이 바뀌었습니다.')};
  const pick=async(c,i)=>{
    active();
    const text=approvalOptions(c)[i];
    requireValue(text&&isVisible(c),'선택 항목을 찾지 못했습니다.');
    if(Number(c.index)!==i){
      requireValue(isEnabled(c)&&await selectItem(c,[text]),'선택 실패 · '+text)
    }
    requireValue(Number(c.index)===i&&!boundDiffers(c),'선택 결과를 확인하세요 · '+text)
  };
  const applyLine=async c=>{
    const opts=approvalOptions(c),i=firstPrincipal(opts);
    await pick(c,i);
    return opts[i]
  };
  active();
  if(typeOf(line)!=='Button')firstPrincipal(approvalOptions(line));
  const snap=snapshot();
  step('부분공개 및 7호 설정');
  const p=approvalOptions(pub).findIndex(x=>norm(x)==='부분공개');
  await pick(pub,p);
  function reason(){
    const hits=[];
    for(const scope of [refreshScope(sc),...newScopes(snap)]){
      for(const c of compsOf(scope)){
        if(typeOf(c)==='CheckBox'&&isReason(textOf(c),7))hits.push({c,scope});
        const i=approvalOptions(c).findIndex(x=>isReason(x,7));
        if(i>=0)hits.push({c,i,scope})
      }
    }
    return hits.length===1?hits[0]:null
  }
  let hit=await waitFor(reason,650);
  if(!hit){
    const b=findButton(compsOf(refreshScope(sc)),['비공개사유','비공개사유선택','비공개근거','비공개사유설정']);
    if(b){active();await clickBtn(b,'비공개사유')}
    hit=await waitFor(reason,1800)
  }
  requireValue(hit,'7호 항목을 확인하지 못했습니다. 부분공개 사유를 확인하세요.');
  const {c,i,scope}=hit;
  const sixes=compsOf(scope).filter(k=>typeOf(k)==='CheckBox'&&isReason(textOf(k),6));
  requireValue(i!=null||sixes.length===1,'6호 체크 상태를 확인할 수 없습니다.');
  const six=sixes[0];
  const checked=()=>i!=null?Number(c.index)===i:marked(c);
  const toggle=async (box,wanted)=>{
    active();
    if(marked(box)===wanted)return;
    requireValue(isEnabled(box),'공개 사유 변경 불가');
    if(typeof box.click==='function')box.click();
    else requireValue(domClick(domOf(box)),'공개 사유 클릭 실패');
    requireValue(await waitFor(()=>marked(box)===wanted,1200),'공개 사유 변경 확인 실패')
  };
  if(i!=null)await pick(c,i);
  else await toggle(c,true);
  if(six)await toggle(six,false);
  const reasonsOK=()=>checked()&&(!six||!marked(six));
  requireValue(reasonsOK(),'6호 해제와 7호 선택 확인 실패');
  const closePopup=async s=>{
    active();
    const cc=compsOf(s);
    requireValue(!findButton(cc,['상신','결재요청','기안','전송']),'결재 창을 직접 확인하세요.');
    await clickBtn(need(findButton(cc,['적용','확인']),'선택창 적용'),'적용');
    requireValue(await waitFor(()=>!alive(s),2000),'선택창 적용 결과를 확인하세요.')
  };
  if(scope.root!==sc.root&&alive(scope))await closePopup(scope);
  step('첫 번째 교장 결재선 적용');
  active();
  line=need(approvalLine(compsOf(refreshScope(sc))),'결재선');
  if(typeOf(line)==='Button'){
    const before=snapshot();
    await clickBtn(line,'결재선');
    const popup=need(await waitFor(()=>newScopes(before).find(s=>compsOf(s).some(k=>/결재선/.test(textOf(k)))),3000),'결재선 선택창');
    const parts=compsOf(popup),ctl=approvalLine(parts);
if(ctl&&typeOf(ctl)!=='Button')await applyLine(ctl);
    else{
      const grids=gridsWithRows(parts).filter(g=>gridHeadCell(g,['결재선명','결재선'])>=0);
      requireValue(grids.length===1,'결재선 목록을 확인하세요.');
      const g=grids[0],d=gridDs(g),col=gridHeadCell(g,['결재선명','결재선']);
      firstPrincipal([g.getCellText(0,col)]);
      active();d.set_rowposition(0);
      requireValue(d.rowposition===0,'첫 번째 결재선 선택 실패')
    }
    await closePopup(popup);
    requireValue(compsOf(refreshScope(sc)).some(k=>/교장/.test(textOf(k))&&/Static|Edit|Combo/.test(typeOf(k))),'교장 결재선 반영 여부를 직접 확인하세요.')
  }else await applyLine(line);
  active();
  const current=compsOf(refreshScope(sc));
  requireValue(Number(pub.index)===p&&norm(approvalOptions(pub)[p])==='부분공개'&&!boundDiffers(pub),'부분공개 재확인 필요');
  if(scope.root===sc.root)requireValue(reasonsOK()&&current.includes(c)&&(!six||current.includes(six)),'6호 해제 및 7호 선택을 다시 확인하세요.');
  else{
    const proof=current.filter(k=>/Static|Edit/.test(typeOf(k))).map(textOf).find(t=>/7\s*호/.test(t));
    requireValue(proof&&!/6\s*호/.test(proof),'적용된 7호 사유를 직접 확인하세요.')
  }
  if(typeOf(line)!=='Button'){
    requireValue(current.includes(line)&&Number(line.index)===firstPrincipal(approvalOptions(line))&&!boundDiffers(line),'결재선 재확인 필요')
  }
  const buttons=current.filter(k=>typeOf(k)==='Button'&&norm(textOf(k))==='결재요청'&&isEnabled(k));
  requireValue(buttons.length===1,'결재요청 버튼을 확인하세요.');
  const btn=buttons[0];
  requireValue(!btn.__ssokRequested,'이미 결재요청을 눌렀습니다.');
  const before=snapshot();
  step('부분공개 · 6호 해제 · 7호 · 교장 결재선 확인 후 결재요청');
  active();
  btn.__ssokRequested=true;
  const cooldown=setTimeout(()=>delete btn.__ssokRequested,30000);cooldown.unref?.();
  btn.click();
  const dialogs=await waitFor(()=>{const all=newScopes(before);return all.length&&all},1800);
  if(dialogs&&dialogs.length===1){
    const dlg=dialogs[0],msg=dialogText(dlg).replace(/\s/g,'');
    if(/^(?:알림|확인)?(?:결재를?요청|결재요청을)하시겠습니까[?？]?$/.test(msg)){
      const ok=findButton(compsOf(dlg),['예','확인']);
      if(ok&&isEnabled(ok)){active();ok.click();return '결재요청 및 확인을 눌렀습니다. 처리 결과를 확인하세요.'}
    }
  }
  return '결재요청을 눌렀습니다. 추가 확인창과 처리 결과를 확인하세요.'
}
// Win+1: reuse the actual Win+2 quick-writing text supplied by AHK.
  function titleTemplateActions(payload) {
    const actions=[];
    for(const form of visibleForms().filter(f=>f.name==='FADMANGEXCN001M01'||f.id==='FADMANGEXCN001M01')){
      const scope=scopeFromRoot(form),cc=compsOf(scope);
      const field=(name,label,kind)=>{
        const named=cc.filter(c=>c.name===name&&typeOf(c)===kind);
        if(named.length===1)return named[0];
        const labels=cc.filter(c=>typeOf(c)==='Static'&&norm(textOf(c))===label);
        return labels.length===1?findNear(cc,labels[0],t=>t===kind):null;
      };
      const title=field('edtCnsulSj','제목','Edit');
      const overview=field('txtareaCnsulSumrCn','개요','TextArea');
      if(!title||!overview)continue;
      actions.push(async()=>{
        const plain=v=>String(v??'').replace(/\r/g,'');
        const read=c=>plain(c.value??c.text??'');
        const active=()=>{
          checkCancel();
          const current=compsOf(scopeFromRoot(form));
          requireValue(cardFocused()&&alive(scope)&&[title,overview].every(c=>current.includes(c)&&isVisible(c)&&isEnabled(c)&&isOnTop(c)),'품의 작성 화면 또는 입력칸이 변경되었습니다.');
        };
        active();
        const originalTitle=read(title),originalOverview=read(overview);
        const compact=v=>String(v??'').replace(/[\s()[\]·]/g,'').toLowerCase();
        const seed=compact(originalTitle);
        requireValue(Array.isArray(payload.templates)&&payload.templates.length,'간단 작성 양식을 불러오지 못했습니다. 쏙을 다시 실행하세요.');
        const templates=payload.templates.map(entry=>{
          const raw=plain(entry.text).replace(/^\uFEFF/,'').trim();
          const match=/^제목\s*[:：]\s*([^\n]+)\n([\s\S]+)$/.exec(raw);
          // 전입금은 제목 표시 없이 첫 줄이 제목인 기존 미완성 양식입니다.
          const transfer=!match&&entry.label==='전입금'?/^([^\n]+)\n([\s\S]+)$/.exec(raw):null;
          const parsed=match||transfer;
          return {...entry,title:parsed?parsed[1].trim():null,body:parsed?parsed[2].trim():raw,
            aliases:[entry.label,...String(entry.keywords??'').split(',')].map(compact).filter(Boolean)};
        });
        let matches=templates.filter(t=>t.aliases.includes(seed)||t.title&&compact(t.title)===seed);
        if(!matches.length){
          matches=templates.filter(t=>t.aliases.some(a=>seed.includes(a)));
          // Broad words should not override a more specific saved template.
          const general=['일반물품','일반용역','계획수립','행사안내','징수(일반)'];
          const specific=matches.filter(t=>!general.includes(t.label));
          if(specific.length)matches=specific;
        }
        if(!matches.length)return 'SSOK_TEMPLATE_NO_MATCH';
        requireValue(matches.length===1,'여러 양식이 해당됩니다: '+matches.map(t=>t.label).join(', ')+'. 제목에 사용할 양식명 하나를 입력하세요.');
        const template=matches[0],newTitle=template.title||originalTitle,newOverview=template.body;
        requireValue(newTitle&&newOverview,'간단 작성 양식의 제목·내용을 확인하세요.');
        requireValue(!boundDiffers(title)&&!boundDiffers(overview),'제목·개요의 화면 값과 연결 값이 다릅니다. 입력을 마친 뒤 다시 누르세요.');
        if(originalTitle===newTitle&&originalOverview===newOverview)return 'OK:이미 같은 간편작성 양식이 입력되어 있습니다.';
        requireValue(!originalOverview.trim(),'개요에 기존 내용이 있어 유지했습니다. 새 양식을 넣으려면 개요를 비운 뒤 Win+1을 누르세요.');
        requireValue([title,overview].every(c=>typeof c.set_value==='function'),'제목·개요 입력 기능을 확인하세요.');
        step('간편작성 양식으로 제목·개요 입력');
        const write=(c,value)=>{
          c.set_value(value);
          if(c.updateToDataset)c.updateToDataset();
          requireValue(read(c)===value&&!boundDiffers(c),'제목·개요 반영을 확인하지 못했습니다.');
        };
        active();
        requireValue(read(title)===originalTitle&&read(overview)===originalOverview,'입력 중 내용이 변경되어 중단했습니다.');
        // Both changes are synchronous; restore only our own values if a setter fails.
        try{
          write(overview,newOverview);
          active();
          requireValue(read(title)===originalTitle,'제목이 변경되어 중단했습니다.');
          write(title,newTitle);
          requireValue(read(overview)===newOverview&&!boundDiffers(overview),'개요 반영을 다시 확인하세요.');
        }catch(e){
          let restored=true;
          for(const [c,before,after] of [[title,originalTitle,newTitle],[overview,originalOverview,newOverview]]){
            try{
              if(read(c)===after)write(c,before);
              else if(read(c)!==before)restored=false;
              if(boundDiffers(c))restored=false;
            }catch{restored=false}
          }
          throw Error(e.message+(restored?' 기존 제목·개요를 유지했습니다.':' 일부 변경이 남았을 수 있으니 제목·개요를 확인하세요.'));
        }
        return 'OK:간단 작성의 '+template.label+' 양식을 '+(template.title?'제목과 개요에':'개요에')+' 입력했습니다.'+(!template.title?' 원본에 제목이 없어 기존 제목을 유지했습니다.':'')+(newOverview.includes('추후 작성')?' 원본이 미완성 양식이므로 본문을 작성해 주세요.':' 금액·기간·빈칸을 확인하세요.');
      });
    }
    return actions;
  }

// Win+5: map captions to bound columns, never use keyboard navigation.
  function quoteActions(payload) {
    const cause=payload.kind==='cause', actions=[];
    const clean=v=>String(v??'').replace(/<[^>]*>/g,'').replace(/필수입력|필수/g,'').replace(/[\s*※()▲▼△▽]/g,'');
    const labels=[['내용','품명','품목명','물품명','품목'],['규격'],['수량'],['단위'],['예상단가','단가','계약단가','원인행위단가'],['예상금액','금액','계약금액','원인행위금액'],['조달수수료'],['용도적요','용도','적요']];
    const components=[...new Set(compsOf({forms:visibleForms(),at:Date.now()}))];
    for(const g of components.filter(c=>typeOf(c)==='Grid'&&isEnabled(c))){
      const d=gridDs(g);
      if(!d||!d.setColumn)continue;
      const prop=(band,i,key)=>g.getCellProperty(band,i,key);
      const indices=band=>Array.from({length:g.getCellCount(band)},(_,i)=>i);
      const cols=labels.map(options=>{
        const heads=indices('head').filter(i=>options.includes(clean(prop('head',i,'text'))));
        if(heads.length!==1)return null;
        const col=prop('head',heads[0],'col');
        const cells=indices('body').filter(i=>String(prop('body',i,'col'))===String(col));
        if(cells.length!==1)return null;
        const i=cells[0],m=/^bind:(.+)$/i.exec(prop('body',i,'text'));
        return m?{i,key:m[1]}:null;
      });
      if(!cols.slice(0,6).every(Boolean)||cause!==!!(cols[6]&&cols[7])||(!cause&&(cols[6]||cols[7])))continue;
      if(new Set(cols.filter(Boolean).map(c=>c.key)).size!==(cause?8:6))continue;
      if(quoteGrids.has(g))continue;
      quoteGrids.add(g);
      actions.push(async()=>{
        const count=()=>d.getRowCount(), read=(r,k)=>String(d.getColumn(r,cols[k].key)??'').trim();
        const active=()=>{
          checkCancel();
          requireValue(cardFocused()&&isVisible(g)&&isEnabled(g)&&gridDs(g)===d,'품목 표 또는 활성 창이 변경되었습니다.');
        };
        const unit=k=>prop('body',cols[3].i,k);
        const cd=lookupDs(g,unit('combodataset')),code=unit('combocodecol'),name=unit('combodatacol');
        function unitValue(u){
          if(!cd&&!/combo/i.test(String(unit('edittype'))+unit('displaytype'))&&!code)return u;
          requireValue(cd&&code&&name,'단위 코드표를 확인하세요.');
          for(const label of [u,...({박스:['BOX','상자'],세트:['SET'],개:['EA']}[u]||[])]){
            for(let i=0;i<cd.getRowCount();i++){
              if(clean(cd.getColumn(i,name)).toUpperCase()===label.toUpperCase()){
                const value=cd.getColumn(i,code);
                if(value!=null&&String(value)!=='')return value;
              }
            }
          }
          throw Error('지원하지 않는 단위: '+u);
        }
        const rows=payload.rows.map((line,i)=>{
          const a=line.split('\t');
          requireValue(a.length===(cause?8:6)&&a[0].trim()&&Number(a[2])>0&&a[4]!==''&&a[5]!==''&&[2,4,5].every(k=>Number.isFinite(Number(a[k]))),(i+1)+'번째 품목 값 확인 필요');
          a[3]=unitValue(a[3]);
          return a;
        });
        const empty=r=>cols.every((c,k)=>!c||k===3||!read(r,k)||([2,4,5,6].includes(k)&&Number(read(r,k))===0));
        const matches=(r,k,v)=>[2,4,5,6].includes(k)?read(r,k)!==''&&Number(read(r,k).replace(/,/g,''))===Number(v):read(r,k)===String(v).trim();
const done=[];
        const expenseForm=g.parent;
        const budget=expenseForm&&expenseForm.dsBgtDtlList;
        const draft=!cause&&g.name==='grdPrdlstDtl'&&expenseForm.name==='FADMANGEXCN001M01'&&expenseForm.dsPrdlstDtlList===d&&budget&&budget.getRowCount()===0;
        if(draft)requireValue(typeof d.addRow==='function','임시 품목 행을 만들 수 없습니다.');
        const available=[];
        for(let row=Math.max(0,Number(g.currentrow)||0);row<count();row++)if(empty(row))available.push(row);
        // Prepare all blank rows before entering the first product.
        while(available.length<rows.length){
          active();step('행추가 '+available.length+' / '+rows.length+' · 품목 입력 준비');
          const box=rectOf(g);
          const buttons=components.filter(c=>{
            if(typeOf(c)!=='Button'||!isEnabled(c)||rootFormOf(c.parent)!==rootFormOf(g.parent)||!/^행추가$/.test(clean(textOf(c)||c.tooltiptext)))return false;
            const b=rectOf(c);
            return b&&b.right>=box.left&&b.left<=box.right&&box.top-b.bottom>=-6&&box.top-b.bottom<160;
          });
          requireValue(buttons.length===1,'품목내역 행추가 버튼을 확인하세요. 입력은 아직 시작하지 않았습니다.');
          const n=count();
          if(draft){
            // Local unsaved products only; no budget row or budget code is invented.
            const r=d.addRow();
            requireValue(r===n,'임시 품목 행 위치를 확인하세요.');
            for(const [key,value] of [['cddcSeCd',expenseForm.fv_cddcSecd],['accnutSeCd',expenseForm.fv_accnutSeCd],['accnutYr',expenseForm.divMain?.form?.cboAccnutYr?.value],['instCd',expenseForm.fv_instCd],['cnsulManId',expenseForm.fv_usid]]){
              if(value!=null&&value!=='')d.setColumn(r,key,value);
            }
          }else buttons[0].click();
          requireValue(await waitFor(()=>count()===n+1,4000,80),'행 추가 결과를 확인하지 못했습니다. 입력은 아직 시작하지 않았습니다.');
          active();
          const added=empty(n)?n:d.rowposition;
          requireValue(added>=0&&added<count()&&empty(added)&&!available.includes(added),'새 빈 행을 확인하지 못했습니다.');
          available.push(added);
        }
        for(const a of rows){
          active();step((done.length+1)+' / '+rows.length+' 품목 입력');
          const r=available[done.length];
          requireValue(r>=0&&r<count()&&empty(r),'입력할 빈 행이 변경되었습니다.');
          d.set_rowposition(r);
          requireValue(d.rowposition===r&&empty(r),'빈 행 선택 실패');
          for(const k of [0,1,3,2,4,5,6,7]){
            if(a[k]==null||a[k]==='')continue;
            active();
            if(!matches(r,k,a[k]))d.setColumn(r,cols[k].key,a[k]);
            requireValue(matches(r,k,a[k]),(done.length+1)+'번째 '+labels[k][0]+' 입력 실패');
          }
          done.push([r,a]);
          await sleep(25);
        }
        active();
        done.forEach(([r,a],i)=>a.forEach((v,k)=>{
          requireValue(v===''||matches(r,k,v),(i+1)+'번째 '+labels[k][0]+' 재확인 필요');
        }));
        const report=[];
        if(payload.kind==='all'){
          const root=rootFormOf(g.parent);
          for(const [label,kind,value] of [['개요','TextArea',payload.overview],['제목','Edit','[품의] 000 운영 물품 구입']]){
            active();
            step(label+' 입력 확인');
            try{
              const cc=components.filter(c=>root&&rootFormOf(c.parent)===root&&isVisible(c));
              const lbs=cc.filter(c=>typeOf(c)==='Static'&&norm(textOf(c))===label);
              const box=lbs.length===1&&findNear(cc,lbs[0],t=>t===kind);
              requireValue(box&&isEnabled(box)&&!box.readonly&&value,'입력칸 확인 필요');
              if(String(box.value??'').trim()||String(box.text??'').trim()){
                report.push(label+' 기존 내용 유지');
                continue;
              }
              requireValue(!boundDiffers(box),'연결 값 확인 필요');
              box.set_value(value);
              if(box.updateToDataset)box.updateToDataset();
              await sleep(250);
              const plain=x=>String(x??'').replace(/\r/g,'');
              requireValue(plain(box.value)===plain(value)&&!boundDiffers(box),'반영 확인 필요');
              report.push(label+' 입력 확인');
            }catch(e){report.push(label+' '+e.message)}
          }
        }
        return 'OK:품목 '+done.length+'건 입력 확인. '+report.join(' / ')+(draft?' 예산 미연결 임시 입력입니다. 저장 전에 예산과 품목 연결을 확인하세요.':' 저장 전에 예산과 문구를 확인하세요.');
      });
    }
    return actions;
  }

 if(mode===9){
   // Only a confirmed review may write back to the original live grid.
   const clean=s=>String(s??'').replace(/[\s*※()]/g,'').replace(/원$/,'');
   const labels=[['품명','품목명','물품명','품목','내용'],['규격'],['수량'],
     ['단가','계약단가','원인행위단가','예상단가'],['금액','계약금액','원인행위금액','예상금액','품의금액']];
   for(let host=window;host.top&&host!==host.top;host=host.parent){
     const frame=host.frameElement,rect=frame?.getBoundingClientRect?.();
     if(!rect||rect.width<=0||rect.height<=0||host.parent.document.elementFromPoint(rect.left+rect.width/2,rect.top+rect.height/2)!==frame)return;
   }
   const allComponents=[];
   for(const form of collectForms())eachColl(form.components,c=>{if(c)allComponents.push(c)});
   for(const g of new Set(allComponents)){
     if(typeOf(g)!=='Grid')continue;
     let current=g,owner=null;
     for(let depth=0;current&&depth<24;depth++,current=current.parent){
       const form=current.form||current;
       if(form.edtCnsulNo||form.edtCaatNo){owner=form;break}
     }
     if(!owner||!formVisible(owner))continue;
     let hidden=false;
     for(let node=g;node&&node!==owner;node=node.parent){
       const basicTab=node.parent?.tabpages&&node.parent.name==='tabBassInfo'||
         node.parent?.parent?.tabpages&&node.parent.parent.name==='tabBassInfo';
       if(node.visible===false&&!basicTab){hidden=true;break}
     }
     if(hidden)continue;
     const element=domOf(owner), bounds=element?.getBoundingClientRect?.();
     if(!bounds)continue;
     const left=Math.max(0,bounds.left),right=Math.min(window.innerWidth,bounds.right);
     const upper=Math.max(0,bounds.top),lower=Math.min(window.innerHeight,bounds.bottom);
     if(right<=left||lower<=upper)continue;
     const front=[.15,.5,.85].some(x=>[.15,.5,.85].some(y=>{
       const hit=document.elementFromPoint(left+(right-left)*x,upper+(lower-upper)*y);
       return hit&&element.contains(hit);
     }));
     if(!front)continue;
     const d=gridDs(g);
     if(!d?.getRowCount())continue;
     const cells=band=>Array.from({length:g.getCellCount(band)},(_,i)=>i);
     const prop=(band,i,key)=>g.getCellProperty(band,i,key);
     const heads=cells('head').map(i=>clean(prop('head',i,'text')));
     if(g.name!=='grdInfo'&&!heads.includes('조달수수료')&&!heads.includes('원인행위금액'))continue;
     const cols=labels.map(names=>{
       const h=cells('head').filter(i=>names.includes(heads[i]));
       if(h.length!==1)return null;
       const col=prop('head',h[0],'col')??h[0];
       const b=cells('body').filter(i=>String(prop('body',i,'col')??i)===String(col));
       return b.length===1?(/^bind:(.+)$/i.exec(prop('body',b[0],'text'))?.[1]||null):null;
     });
     if(!cols[0]||!cols[2]||(!cols[3]&&!cols[4])||new Set(cols.filter(Boolean)).size!==cols.filter(Boolean).length)continue;
     found.push(()=>{
       if(g.isEditorShow?.())return '편집 중인 셀을 확정하고 다시 실행하세요.';
       const rows=[],indices=[];
       const number=v=>/^\d+(?:,\d{3})*(?:\.\d+)?원?$/.test(v)?Number(v.replace(/[,원]/g,'')):NaN;
       for(let i=0;i<d.getRowCount();i++){
         const [name,spec,q,u,a]=cols.map(k=>k?String(d.getColumn(i,k)??'').trim():'');
         if(!name&&!spec&&[q,u,a].every(v=>!v||number(v)===0))continue;
         const qty=number(q), amount=a?number(a):number(u)*qty;
         if(!name||![qty,amount].every(v=>Number.isSafeInteger(v)&&v>0))
           return (i+1)+'행의 품명·수량·금액을 확인하세요. 품목을 일부만 추출하지 않았습니다.';
         indices.push(i);
         rows.push({name,spec,qty,amount});
       }
       const mark=Symbol.for('ssok.purchase');
       const snapshot=()=>JSON.stringify([cols,Array.from({length:d.getRowCount()},(_,i)=>cols.map(k=>k?d.getColumn(i,k):null))]);
       // Bind to the business document and semantic values, not a temporary Grid object.
       let owner=g,documentId='',documentTitle='';
       for(let depth=0;owner&&depth<24;depth++,owner=owner.parent){
         const form=owner.form||owner;
         const no=form.edtCnsulNo||form.edtCaatNo;
         if(no){
           documentId=String(no.value??no.text??'').trim();
           const title=form.edtCnsulSj||form.edtCaatSj;
           documentTitle=String(title?.value??title?.text??'').trim();
           if(documentId)break;
         }
       }
       const source={document:documentId,title:documentTitle,rows,units:indices.map(i=>cols[3]?number(String(d.getColumn(i,cols[3])).trim()):null)};
       const canonical=list=>JSON.stringify(list.map(r=>[
         String(r.name??'').trim(),String(r.spec??'').trim(),Number(r.qty),Number(r.amount)
       ]));
       if(job.begin&&rows.length)g[mark]={id:job.begin,d,raw:snapshot(),source};
       if(job.check){
         const previousMark=g[mark],expected=job.source||previousMark?.source;
         if(previousMark&&previousMark.id!==job.check)
           return '다른 원인행위의 대조 작업이 열려 있습니다. 입력하지 않았습니다.';
         if(!expected?.rows||canonical(expected.rows)!==canonical(rows))
           return '처음 가져온 품목·수량·금액과 현재 품목표가 다릅니다. 입력하지 않았습니다.';
         if(expected.document&&expected.document!==documentId)
           return '구매내역을 가져온 원인행위번호와 현재 문서가 다릅니다. 입력하지 않았습니다.';
         if(expected.units&&JSON.stringify(expected.units)!==JSON.stringify(source.units))
           return '처음 가져온 단가와 현재 단가가 다릅니다. 입력하지 않았습니다.';
         if(!expected.document&&!(previousMark?.id===job.check&&previousMark.d===d)){
           if(!documentId)return '원인행위번호를 확인할 수 없습니다. 기본정보를 확인하세요.';
           if(job.apply)return {needsSourceConfirmation:true,source};
         }
         const original={id:job.check,d,raw:snapshot(),source};
         if(job.apply){
           const {updates,paid}=job.apply;
           const partial=job.apply.partial===true;
           if(!cols[3]||!cols[4]||!d.setColumn||!isEnabled(g)||!cardFocused())
             return '수량·단가·금액을 수정할 수 있는 원인행위 화면인지 확인하세요.';
           if(!Array.isArray(updates)||updates.length!==rows.length||!updates.some(x=>x!==null)||updates.some((x,i)=>x===null?!partial:(
             !x||typeof x!=='object'||!x.name?.trim()||typeof x.spec!=='string'||(!cols[1]&&x.spec)||
             !Number.isSafeInteger(x.qty)||x.qty<=0||!Number.isFinite(x.unit)||x.unit<0||!Number.isSafeInteger(x.amount??x.qty*x.unit)||(x.amount??x.qty*x.unit)<0||((x.unit===0||(x.amount??x.qty*x.unit)===0)&&!(x.shippingRow&&/^(배송비|택배비|운송비|운임)(?:[\s(（:：].*)?$/.test(rows[i].name)))))||
             updates.reduce((s,x)=>s+(x?(x.amount??x.qty*x.unit):0),0)!==paid)
             return '품목 합계·결제금액·기준 총액을 다시 확인하세요.';
           g[mark]=original;
           const backup=indices.map(i=>cols.map(k=>k?d.getColumn(i,k):null));
           const values=updates.map((x,i)=>x===null?backup[i]:[x.name,x.spec,x.qty,x.unit,x.amount??x.qty*x.unit]);
           const matches=(i,k,v)=>{
             const actual=d.getColumn(i,cols[k]);
             if(Object.is(actual,v))return true;
             return k<2?String(actual??'').trim()===String(v??'').trim():
               number(String(actual).trim())===number(String(v).trim());
           };
           const sameGrid=()=>gridDs(g)===d&&g[mark]===original&&d.getRowCount()===original.count;
           original.count=d.getRowCount();
           function write(matrix){
             matrix.forEach((line,r)=>line.forEach((v,k)=>{
               if(!sameGrid())throw Error('표 변경');
               if(cols[k]&&!matches(indices[r],k,v))d.setColumn(indices[r],cols[k],v);
             }));
             if(!sameGrid()||!matrix.every((line,r)=>line.every((v,k)=>!cols[k]||matches(indices[r],k,v))))
               throw Error('반영 확인 실패');
           }
           try{write(values)}
           catch(e){
             try{write(backup);if(snapshot()!==original.raw)throw Error()}
             catch{return '일부 수정이 남았을 수 있습니다. 저장하지 말고 원본과 대조하세요.'}
             return '입력 실패로 기존 품목 값을 복구했습니다. 저장 전 확인하세요.';
           }
           delete g[mark];
           return {applied:true};
         }
       }
       return rows.length?{rows,source}:'구매 품목이 없습니다.';
     });
   }
   return;
 }
 if(mode===5){
   if(quotePayload?.kind==='template'){
     state.status='품의 제목에 맞는 간편작성 양식 확인';
     for(const action of titleTemplateActions(quotePayload))found.push(action);
     return;
   }
   state.status='품목내역 표 확인';
   for(const action of quoteActions(quotePayload))found.push(action);
   return;
 }
 if(mode===8){
   state.status='공개구분과 결재선 찾는 중';
   const approvals=approvalActions();
   for(const action of (approvals.length?approvals:receiptApprovalActions()))found.push(action);
   return;
 }
 if(mode===6){receiptCards();return;}
 if(mode===7)finishScopes();
 }
 visit(window);
 if(mode===5&&quotePayload?.kind==='template'&&found.length!==1)return found.length?'품의 작성 화면 한 개만 표시해 주세요.':'SSOK_TEMPLATE_NO_FORM';
 if(mode===9)return found.length===1?found[0]():found.length?'작업할 원인행위 작성 화면을 앞에 표시해 주세요.':'원인행위 작성 화면을 열어 주세요. 목록 화면에서는 실행할 수 없습니다.';
 if(job.preview&&state.contract)return state.contract;
 if(job.preview)return '작성 화면 후보 '+(state.candidates||0)+'개 / 앞에 보이는 화면 '+found.length+'개'+(found.length===1?' · '+state.detail:found.length?' · 최대화 필요':' · '+(state.reason||'작성 화면 없음'));
 if(mode===6&&found.length!==1)return found.length?'앞에 보이는 작성 화면이 여러 개입니다. 작업할 화면을 최대화하세요.':'Win+2 확인 필요 · '+(state.reason||'Nexacro 입력 폼 없음')+' · 품의접수목록에서 연 원인행위 기본정보를 확인하세요.';
 if(mode===5&&found.length!==1)return '선택한 유형에 맞는 품목내역 표 한 개를 표시하세요. 원인행위는 조달수수료와 용도 열이 필요합니다.';
 if(found.length!==1)return mode===8?'공개구분과 결재선이 보이는 결재 화면 한 개를 열어 주세요.':'원인행위 작성 화면 한 개를 기본정보 탭에서 열어 주세요.';
 window.__ssokCard=state;
 found[0]().then(s=>state.done=s).catch(e=>state.done='중단 · '+e.message);
 return '';
}

(()=>{
  if (window.__NONO_WIDGET_SYNC_037) return;
  window.__NONO_WIDGET_SYNC_037 = true;

  let lastSignature='';
  let debounceTimer=null;

  const norm=u=>{
    try{
      const x=new URL(u);
      x.hash=''; x.search='';
      return x.toString().replace(/\/$/,'');
    }catch{return u||'';}
  };

  const isDot=()=>/^https:\/\/chatgpt\.com\/dots\//i.test(location.href);

  const settings=cb=>chrome.storage.local.get({nonoUrl:'',autoSync:true},s=>{
    if(!s.nonoUrl && isDot()){
      const clean=norm(location.href);
      chrome.storage.local.set({nonoUrl:clean});
      s.nonoUrl=clean;
    }
    cb(s);
  });

  function onNono(s){
    if(!s.nonoUrl) return isDot();
    const here=norm(location.href), target=norm(s.nonoUrl);
    return here===target || here.startsWith(target+'/');
  }

  function visible(el){
    if(!el) return false;
    const st=getComputedStyle(el);
    if(st.display==='none'||st.visibility==='hidden'||Number(st.opacity)===0) return false;
    const r=el.getBoundingClientRect();
    return r.width>1 && r.height>1;
  }

  function cleanClone(node){
    if(!node) return null;
    const clone=node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"], .sr-only'
    ).forEach(x=>x.remove());
    return clone;
  }

  function normalizeText(s){
    return (s||'')
      .replace(/\u00a0/g,' ')
      .replace(/[ \t]+\n/g,'\n')
      .replace(/\n[ \t]+/g,'\n')
      .replace(/[ \t]{2,}/g,' ')
      .replace(/\n{3,}/g,'\n\n')
      .trim();
  }

  function richText(root){
    let out='';
    const append=s=>{ out+=s; };
    function walk(n){
      if(!n) return;
      if(n.nodeType===Node.TEXT_NODE){ append(n.nodeValue||''); return; }
      if(n.nodeType!==Node.ELEMENT_NODE) return;

      const tag=(n.tagName||'').toUpperCase();
      if(tag==='A'){
        let href='';
        try{
          const raw=n.getAttribute('href')||'';
          if(raw) href=new URL(raw,location.href).href;
        }catch{}
        if(href && /^https?:\/\//i.test(href)){
          append('[');
          for(const c of Array.from(n.childNodes)) walk(c);
          append(']('+href+')');
        }else{
          for(const c of Array.from(n.childNodes)) walk(c);
        }
        return;
      }
      if(tag==='STRONG'||tag==='B'){
        append('**'); for(const c of Array.from(n.childNodes)) walk(c); append('**'); return;
      }
      if(tag==='EM'||tag==='I'){
        append('*'); for(const c of Array.from(n.childNodes)) walk(c); append('*'); return;
      }
      if(tag==='BR'){ append('\n'); return; }

      const block=['P','DIV','LI','UL','OL','H1','H2','H3','H4','H5','H6','PRE','BLOCKQUOTE'];
      if(tag==='LI') append('• ');
      for(const c of Array.from(n.childNodes)) walk(c);
      if(block.includes(tag)) append('\n');
    }
    walk(root);
    return normalizeText(out);
  }

  function compactSummary(text){
    const lines=normalizeText(text).split(/\n+/)
      .map(x=>x.trim())
      .filter(Boolean)
      .map(x=>x
        .replace(/\[([^\]]+)\]\(https?:\/\/[^\)]+\)/gu,'$1')
        .replace(/\*\*([^*]+)\*\*/gu,'$1')
        .replace(/\*([^*]+)\*/gu,'$1')
        .replace(/^[•\-]\s*/u,'')
        .trim());

    if(!lines.length) return [];
    return lines.slice(0,4);
  }

  function latestAssistantNode(){
    const roleNodes=[...document.querySelectorAll('[data-message-author-role="assistant"]')];
    for(let i=roleNodes.length-1;i>=0;i--){
      if(visible(roleNodes[i]) && (roleNodes[i].innerText||'').trim()) return roleNodes[i];
    }

    const markdown=[...document.querySelectorAll('main .markdown, main [class*="markdown"]')];
    for(let i=markdown.length-1;i>=0;i--){
      if(visible(markdown[i]) && (markdown[i].innerText||'').trim()) return markdown[i];
    }

    const root=document.querySelector('main')||document.querySelector('[role="main"]');
    if(!root) return null;
    const selectors=['article','[role="article"]','[data-testid*="message"]','[class*="message"]','[class*="Message"]'];
    const candidates=[...root.querySelectorAll(selectors.join(','))]
      .filter(visible)
      .filter(el=>!el.closest('form,nav,aside,header'))
      .filter(el=>{
        const t=(el.innerText||'').trim();
        return t.length>=8 && t.length<=30000;
      });
    return candidates.length?candidates[candidates.length-1]:null;
  }

  function latestPayload(){
    const node=latestAssistantNode();
    if(!node) return {text:'',summary:[]};
    const clone=cleanClone(node);
    const text=richText(clone);
    return {text,summary:compactSummary(text)};
  }

  function heartbeat(){
    settings(s=>{
      if(!onNono(s)) return;
      chrome.runtime.sendMessage({type:'heartbeat',sourceUrl:location.href},()=>void chrome.runtime.lastError);
    });
  }

  function sync(force=false){
    settings(s=>{
      if(!force && !s.autoSync) return;
      if(!onNono(s) && !force) return;

      const p=latestPayload();
      if(!p.text) return;
      const sig=location.href+'|'+p.text;
      if(!force && sig===lastSignature) return;
      lastSignature=sig;

      chrome.runtime.sendMessage({
        type:'status',
        raw:p.text,
        summary:p.summary,
        sourceUrl:location.href
      },()=>void chrome.runtime.lastError);
    });
  }

  chrome.runtime.onMessage.addListener((msg,_sender,sendResponse)=>{
    if(msg&&msg.type==='force_sync'){
      const p=latestPayload();
      sync(true);
      sendResponse({ok:true,found:!!p.text});
      return;
    }
    if(msg&&msg.type==='refresh_connection'){
      heartbeat(); sync(false); sendResponse({ok:true}); return;
    }
    if(msg&&msg.type==='probe'){
      sendResponse({ok:true,url:location.href,found:!!latestPayload().text}); return;
    }
  });

  new MutationObserver(()=>{
    clearTimeout(debounceTimer);
    debounceTimer=setTimeout(()=>sync(false),900);
  }).observe(document.documentElement,{childList:true,subtree:true,characterData:true});

  heartbeat();
  setTimeout(()=>{heartbeat();sync(false);},700);
  setTimeout(()=>sync(false),1800);
  setInterval(heartbeat,60000);
})();

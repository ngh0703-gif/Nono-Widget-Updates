const BASE='http://127.0.0.1:27183';

function utf8Base64(obj){
  const bytes=new TextEncoder().encode(JSON.stringify(obj));
  let bin='';
  for(const b of bytes) bin+=String.fromCharCode(b);
  return btoa(bin);
}

async function local(path,payload){
  try{
    const body=payload?utf8Base64(payload):undefined;
    const r=await fetch(BASE+path,{
      method:payload?'POST':'GET',
      headers:payload?{'Content-Type':'text/plain;charset=US-ASCII'}:{},
      body
    });
    if(!r.ok) return {ok:false,error:'HTTP '+r.status};
    return await r.json();
  }catch(e){
    return {ok:false,error:String(e)};
  }
}

chrome.runtime.onMessage.addListener((msg,sender,sendResponse)=>{
  (async()=>{
    if(!msg||!msg.type) return sendResponse({ok:false,error:'bad_message'});

    if(msg.type==='status'){
      const out=await local('/status',{
        raw:msg.raw||'',
        summary:Array.isArray(msg.summary)?msg.summary:[],
        sourceUrl:(sender.tab&&sender.tab.url)||msg.sourceUrl||''
      });
      if(out.ok){
        chrome.action.setBadgeText({text:'●'});
        chrome.action.setBadgeBackgroundColor({color:'#ff5252'});
      }
      return sendResponse(out);
    }

    if(msg.type==='heartbeat'){
      return sendResponse(await local('/heartbeat',{
        sourceUrl:(sender.tab&&sender.tab.url)||msg.sourceUrl||''
      }));
    }

    if(msg.type==='ping'){
      return sendResponse(await local('/ping'));
    }

    return sendResponse({ok:false,error:'unknown_type'});
  })();
  return true;
});

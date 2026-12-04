const $=id=>document.getElementById(id);
const stat=(t,b=false)=>{
  $('status').textContent=t;
  $('status').style.color=b?'#ef7373':'#81c784';
};

function activeTab(cb){
  chrome.tabs.query({active:true,currentWindow:true},tabs=>cb(tabs&&tabs[0]));
}

async function injectAndProbe(tab){
  if(!tab || !tab.id || !tab.url || !tab.url.startsWith('https://chatgpt.com/')){
    throw new Error('먼저 노노(dot) ChatGPT 탭을 열어주세요.');
  }

  // Important: an unpacked extension installed after a tab was already open
  // does NOT automatically inject declared content_scripts into that old tab.
  await chrome.scripting.executeScript({
    target:{tabId:tab.id},
    files:['content.js']
  });

  return await new Promise((resolve,reject)=>{
    chrome.tabs.sendMessage(tab.id,{type:'probe'},r=>{
      if(chrome.runtime.lastError)
        return reject(new Error(chrome.runtime.lastError.message));
      if(!r || !r.ok)
        return reject(new Error('노노 탭 연결 확인에 실패했습니다.'));
      resolve(r);
    });
  });
}

chrome.storage.local.get({nonoUrl:'',autoSync:true},s=>{
  $('auto').checked=s.autoSync;
  if(s.nonoUrl) stat('노노 지정됨:\n'+s.nonoUrl);
});

$('auto').onchange=()=>chrome.storage.local.set({autoSync:$('auto').checked});

$('set').onclick=()=>activeTab(async tab=>{
  try{
    if(!tab || !tab.url || !tab.url.startsWith('https://chatgpt.com/'))
      throw new Error('먼저 노노(dot) ChatGPT 탭을 열어주세요.');

    const clean=tab.url.split('#')[0].split('?')[0].replace(/\/$/,'');
    await chrome.storage.local.set({nonoUrl:clean});

    const probe=await injectAndProbe(tab);

    await new Promise((resolve,reject)=>{
      chrome.tabs.sendMessage(tab.id,{type:'refresh_connection'},r=>{
        if(chrome.runtime.lastError)
          return reject(new Error(chrome.runtime.lastError.message));
        resolve(r);
      });
    });

    stat(
      '노노 탭 연결 성공.\n' +
      (probe.found
        ? '현재 답변도 감지했습니다. 잠시 후 위젯에 표시됩니다.'
        : '연결은 됐지만 현재 화면에서 노노 답변은 아직 찾지 못했습니다.')
    );
  }catch(e){
    stat('탭 연결 실패:\n'+e.message+'\n\n노노 탭을 새로고침하지 않아도 되도록 자동 주입을 시도했지만 실패했습니다.',true);
  }
});

$('sync').onclick=()=>activeTab(async tab=>{
  try{
    const probe=await injectAndProbe(tab);
    await new Promise((resolve,reject)=>{
      chrome.tabs.sendMessage(tab.id,{type:'force_sync'},r=>{
        if(chrome.runtime.lastError)
          return reject(new Error(chrome.runtime.lastError.message));
        if(!r || !r.found)
          return reject(new Error('현재 화면에서 노노 답변을 찾지 못했습니다.'));
        resolve(r);
      });
    });
    stat('현재 최신 노노 답변 전체를 Windows 위젯으로 전송했습니다.');
  }catch(e){
    stat('즉시 동기화 실패:\n'+e.message,true);
  }
});

$('test').onclick=()=>chrome.runtime.sendMessage({type:'ping'},r=>{
  if(chrome.runtime.lastError||!r||!r.ok)
    stat('Windows 연결 실패. 설치 상태를 확인해 주세요.',true);
  else
    stat('Windows 자동연결 정상.');
});

$('open').onclick=()=>chrome.storage.local.get({nonoUrl:'https://chatgpt.com/'},s=>
  chrome.tabs.create({url:s.nonoUrl||'https://chatgpt.com/'})
);
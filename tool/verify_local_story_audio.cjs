// Real Chrome media decoding via an isolated DevTools target. No account/session
// access, no AI/TTS calls, and no production story publication.
const fs = require('node:fs');
const arg = (name, fallback) => process.argv.find(v => v.startsWith(name+'='))?.slice(name.length+1) ?? fallback;
async function main() {
  const port=arg('--cdp-port','9338');
  const endpoint=`http://127.0.0.1:${Number(port)}`;
  const info=await (await fetch(endpoint+'/json/version')).json();
  const ws=new WebSocket(info.webSocketDebuggerUrl);await new Promise((r,j)=>{ws.onopen=r;ws.onerror=j;});
  let id=0;const pending=new Map();
  ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.id&&pending.has(m.id)){const {r,j}=pending.get(m.id);pending.delete(m.id);m.error?j(Error('CDP command failed')):r(m.result);}};
  const command=(method,params={},sessionId)=>new Promise((r,j)=>{const key=++id;pending.set(key,{r,j});ws.send(JSON.stringify({id:key,method,params,...(sessionId?{sessionId}:{})}));});
  let target;
  try {
    target=(await command('Target.createTarget',{url:'about:blank'})).targetId;
    const session=(await command('Target.attachToTarget',{targetId:target,flatten:true})).sessionId;
    await command('Page.enable',{},session);
    await command('Page.navigate',{url:'http://localhost:8891/'},session);
    await new Promise(r=>setTimeout(r,1500));
    const expression=`(async()=>{
      const delay=ms=>new Promise(r=>setTimeout(r,ms));
      const event=(a,name)=>new Promise((r,j)=>{const t=setTimeout(()=>{a.removeEventListener(name,done);j(Error('media_event_timeout'));},7000);function done(){clearTimeout(t);r();}a.addEventListener(name,done,{once:true});});
      const m=await(await fetch('http://127.0.0.1:8895/manifest.json')).json();
      if(m.stories.length!==24||m.status!=='draft'||m.humanApproved!==false||m.audioApproved!==false)throw Error('invalid_manifest');
      const results=[];
      const selected=${JSON.stringify(arg('--story',''))};
      for(const item of m.stories.filter(item=>!selected||item.storyId===selected)){
        const a=new Audio();let outcome;let stage='fetch';
        try{
          if(item.revision!==3)throw Error('wrong_revision');
          const url='http://127.0.0.1:8895/'+item.audioFile;
          const bytes=await(await fetch(url)).arrayBuffer();
          const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('');
          if(hash!==item.audioSha256)throw Error('audio_hash');
          const e=await(await fetch(url.replace(/\\.wav$/,'.envelope.json'))).json();
          if(e.audioSha256!==hash||e.levels.length!==Math.ceil(e.durationMs/40))throw Error('envelope_hash');
          stage='metadata';const loaded=event(a,'loadedmetadata');a.src=url;a.load();await loaded;
          if(Math.abs(a.duration-item.durationSeconds)>.03)throw Error('duration');
          stage='play';await a.play();await delay(110);if(a.paused||a.currentTime<=0)throw Error('play');
          stage='pause';a.pause();const p=a.currentTime;await delay(70);if(!a.paused||Math.abs(a.currentTime-p)>.03)throw Error('pause');
          stage='seek';let seeking=event(a,'seeked');a.currentTime=a.duration/2;await seeking;
          if(Math.abs(a.currentTime-a.duration/2)>.1)throw Error('seek');
          stage='completion';seeking=event(a,'seeked');a.currentTime=Math.max(0,a.duration-.08);await seeking;
          const ended=event(a,'ended');await a.play();await ended;if(!a.ended)throw Error('completion');
          stage='replay';seeking=event(a,'seeked');a.currentTime=0;await seeking;await a.play();await delay(100);
          if(a.paused||a.currentTime<=0||a.ended)throw Error('replay');
          outcome={storyId:item.storyId,revision:item.revision,durationSeconds:a.duration,audioHashVerified:true,envelopeBound:true,play:true,pause:true,seek:true,completion:true,replay:true};
        }catch(error){outcome={storyId:item.storyId,passed:false,stage,error: error.message==='media_event_timeout'?'media_event_timeout':'media_verification_failed'};}
        finally{a.pause();a.removeAttribute('src');a.load();}
        results.push(outcome);
      }
      return {kind:'isolated_chrome_real_media_not_authenticated_app_flow',stories:results,passed:results.filter(r=>r.replay===true).length,total:results.length};
    })()`;
    const response=await command('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true,timeout:240000},session);
    if(response.exceptionDetails)throw Error('Browser media audit could not complete');
    const report=response.result.value;
    const output=arg('--output','');if(output)fs.writeFileSync(output,JSON.stringify(report,null,2),{mode:0o600});
    console.log(JSON.stringify({kind:report.kind,passed:report.passed,total:report.total}));
    if(report.passed!==(arg('--story','')?1:24))process.exitCode=1;
  }finally {if(target)await command('Target.closeTarget',{targetId:target}).catch(()=>{});ws.close();}
}
main().catch(()=>{console.error('Local Chrome media verification failed; no SDK secrets are printed.');process.exitCode=1;});

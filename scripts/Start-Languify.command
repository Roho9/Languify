#!/bin/zsh
set -eu
umask 077
cd "${0:A:h:h}"
[[ -d backend/node_modules ]] || { echo 'Run npm ci in backend before the first launch.'; exit 1; }
command -v node >/dev/null && command -v npm >/dev/null || { echo 'Install Node 22.17.1 or newer.'; exit 1; }
mode="${1:-phone}"
[[ "$mode" == phone || "$mode" == --self-test ]] || exit 2
if [[ "$mode" == phone ]]; then
    /usr/bin/open -a Xcode "$PWD/Languify.xcodeproj"
    echo 'In Xcode choose Languify, select your iPhone and use the same team for both targets.'
    echo 'The project works without the answer server for on-device transcription.'
    echo 'For spoken answers, keep this Mac and the iPhone on the same trusted Wi-Fi.'
    echo 'Use only made-up speech. The local test connection is unencrypted.'
    echo 'On the iPhone open Settings → Wi-Fi → ⓘ next to your network → IPv4 Address.'
    read "phone?iPhone IP address (press Return for transcription only)  "
    [[ -n "$phone" ]] || exit 0
else
    phone=local
fi
(cd backend && npm run --silent build)
export LANGUIFY_MAC_HOST="$(/usr/sbin/scutil --get LocalHostName).local"
node --input-type=module - "$mode" "$phone" <<'NODE'
import {randomUUID,randomBytes} from 'node:crypto';
import {networkInterfaces} from 'node:os';
import {isIPv4} from 'node:net';
import {lookup} from 'node:dns/promises';
import {existsSync, readFileSync} from 'node:fs';
import {buildApp} from './backend/dist/app.js';
import {TokenService, AppleIdentityVerifier} from './backend/dist/auth/tokens.js';
import {SQLiteUsageStore} from './backend/dist/quota/store.js';
import {OllamaLanguageAI} from './backend/dist/ai/ollama.js';
import {ConcurrencyLimiter} from './backend/dist/ai/limiter.js';
import {DEFAULT_CATALOG} from './backend/dist/quota/plans.js';
import {AppStoreTransactionVerifier} from './backend/dist/entitlements.js';

const test = process.argv[2] === '--self-test';
const host = process.env.LANGUIFY_MAC_HOST;
const bad = message => { console.error(message); process.exit(1); };
const wifi = networkInterfaces().en0?.find(i => i.family==='IPv4' && !i.internal && /^(?:10\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)/.test(i.address));
if (!host || !/^[A-Za-z0-9-]+\.local$/.test(host)) bad('Check your Mac local network name.');
if (!wifi) bad('Connect this Mac to private Wi-Fi and try again.');
const phone = test ? wifi.address : process.argv[3].trim();
const sameNetwork = ip => ip.split('.').every((part,i) => ((Number(part)^Number(wifi.address.split('.')[i])) & Number(wifi.netmask.split('.')[i]))===0);
if (!isIPv4(phone) || !sameNetwork(phone) || (!test && phone===wifi.address)) bad('Enter the iPhone IPv4 address on this same Wi-Fi network.');
if (!existsSync('Config/Local.xcconfig') || !(await lookup(host,{all:true,family:4})).some(i=>i.address===wifi.address) ||
    !readFileSync('Config/Local.xcconfig','utf8').split(/\r?\n/).some(line =>
      /^\s*LANGUIFY_API_BASE_URL\s*=/.test(line) && line.split('=')[1].trim()==='http:/$()/'+host+':8787')) bad('Check the Mac local network name and the app’s Debug URL.');
const model = 'gemma3:27b', baseUrl = 'http://127.0.0.1:11434';
const installed = await fetch(baseUrl+'/api/tags',{redirect:'error',signal:AbortSignal.timeout(4000)}).then(r=>r.json()).catch(()=>null);
if (!installed?.models?.some(m=>m.name===model)) bad('Start Ollama on this Mac and check that Gemma 3 27B is available.');
const ai = new OllamaLanguageAI({baseUrl,model,keepAlive:'30m',timeoutMs:55000});
console.log('Loading Gemma on this Mac for faster first answers…');
const loading = performance.now();
try {
  await ai.prewarm();
  console.log('Model ready in '+((performance.now()-loading)/1000).toFixed(1)+' s.');
}
catch { console.log('Could not preload Gemma. The first question may take longer.'); }
const store = new SQLiteUsageStore(':memory:');
const bundleId='app.languify.Languify';
const app = await buildApp({
  ai,
  tokens:new TokenService(randomBytes(48).toString('hex'),store),apple:new AppleIdentityVerifier(bundleId),
  store,catalog:DEFAULT_CATALOG,transactions:new AppStoreTransactionVerifier(DEFAULT_CATALOG,{environment:'Xcode',bundleId}),
  logLevel:'silent',guestOnly:true,aiLimiter:new ConcurrencyLimiter(1,0,3000)
});
// Accept the selected iPhone and this Mac only. No change to firewall rules or Ollama's bind address.
app.server.prependListener('connection',socket=>{
  if (socket.remoteAddress!==phone && socket.remoteAddress!==wifi.address) socket.destroy();
});
let ended=false;
async function stop() {
  if (ended) return;
  ended=true;
  await app.close();
  store.close();
  console.log('Stopped the local answer service.');
}
try {
  await app.listen({host:wifi.address,port:8787});
  const url='http://'+wifi.address+':8787';
  if (!(await (await fetch(url+'/healthz')).json()).ok) throw Error('Health check failed');
  if (test) {
    console.log('Local Wi-Fi bind, host name, Ollama model and API health verified.');
    const reg=await fetch(url+'/v1/auth/install',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({install_id:randomUUID()})});
    if(!reg.ok) throw Error('Guest registration failed');
    const auth={authorization:'Bearer '+(await reg.json()).token};
    const text='meeting mudinjathum veettukku varen';
    const started = performance.now();
    const res=await fetch(url+'/v1/rewind/explain',{method:'POST',headers:{...auth,'content-type':'application/json'},
      body:JSON.stringify({language:'ta',kind:'word',sounds_like:'mudinjathum',question:'What does that word mean?',learner:{comprehension:4,reading:1,speaking:2,recent_words:[]},transcript:{language_code:'ta',window_seconds:30,primary:[{text,start:0,end:4,alternatives:[]}],english:[]}})});
    const body=await res.json();
    console.log('Invented Tamil sample',res.status,body.status,body.items?.length,((performance.now()-started)/1000).toFixed(1)+' s');
    if(!res.ok||body.status!=='answered'||!body.items?.length) throw Error('Explanation check failed');
    if((await fetch(url+'/v1/account',{method:'DELETE',headers:auth})).status!==204)throw Error('Guest cleanup failed');
    await stop();
  } else {
    console.log('Ready. On your iPhone open http://'+host+':8787/healthz in Safari and look for "ok":true.');
    console.log('Keep this window open while testing. Press Control-C to stop. Automatic stop after 60 minutes.');
    process.once('SIGINT',stop);
    process.once('SIGTERM',stop);
    setTimeout(stop,60*60*1000).unref();
  }
} catch(e) {
  console.error(e.code==='EADDRINUSE'?'Port 8787 is already in use. Check the other test window.':e.message);
  await stop();
  process.exitCode=1;
}
NODE

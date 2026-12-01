/*
 * Postlore — Upload feature (extracted verbatim)
 *
 * Source: https://claude.ai/artifact/6peLB5edR275J6FTkziqFT (#upload route)
 * Pulled from the published page's inline <script>. The code is unchanged and was
 * not run. Only the upload-related pieces are here, so this file does not run on
 * its own. It expects these globals from the rest of the app:
 *   state:   S (posts, user, ...), VID (post id -> video object URL)
 *   helpers: $, esc, ic, fmt, ago, now, top, empty, thumb, srcLabel, byDate,
 *            baseFor, eng, median, pct, avg, settled, ideas, toast, save, render,
 *            openLayer, closeLayer, mascot, STATES, demoData, sim
 *   runtime: window.claude.use('sample') (artifact "ask Claude" capability)
 *
 * Original line numbers (in the saved page source) are noted on each section.
 */

/* ===== AI setup + coaches (lines 305-327) ===== */
/* ---------- AI (Claude via page capability) ---------- */
let AI=null,AIimg=false;
if(window.claude&&claude.use)claude.use('sample').then(s=>{AI=s;if(s&&s.limits)s.limits().then(l=>{AIimg=!!(l&&l.images)}).catch(()=>{});render()}).catch(()=>{});
const parseJSON=t=>{const a=t.indexOf('{'),b=t.lastIndexOf('}');return JSON.parse(t.slice(a,b+1))};
function ruleCoach(p){const b=baseFor(p),x=b?p.views/b:null,e=eng(p),ps=S.posts.filter(settled),be=median(ps.map(eng)),roast=S.user.roast;const good=[],bad=[];
 if(x&&x>=1.2)good.push(`Reach: ${fmt(p.views)} views, ${x.toFixed(1)}× your usual.`);else if(x)bad.push(`Reach: ${fmt(p.views)} views, ${pct(x,0)} of your usual ${fmt(b)}.`);
 if(e!=null&&be){(e>=be?good:bad).push(`Engagement rate ${pct(e)} vs your median ${pct(be)}.`)}
 if(p.saves/p.views>.018)good.push(`Saves are strong (${fmt(p.saves)}). People want to come back to this.`);
 if(p.curve){const d=1-p.curve[1];(d<.38?good:bad).push(`${pct(d,0)} left in the first tenth of the video.`)}else bad.push('No retention data for this post, so I can\'t judge the hook. Add average watch % in Upload.');
 const sum=x==null?'Not enough history to compare yet. Every icon starts somewhere.':x>=1.8?(roast?'Bestie, the algorithm is obsessed with you. Act normal.':'This one broke out. Nice work.'):x<=.5?(roast?'Your audience left before the plot even started. The opening needs an intervention.':'This one under-delivered on reach. Let\'s find out why.'):(roast?'Solidly mid. Respectfully. The bones are good.':'Right around your usual. Steady.');
 return{summary:sum,worked:good.length?good:['You posted it. That counts more than people admit.'],improve:bad.length?bad:['Nothing obviously broken. Test one variable next time.'],recs:ideas().slice(0,3).map(i=>({title:i.t,why:i.why})),hooks:['“I paid $4 for this and you won\'t believe the after”','Start on the finished look, then cut to “3 hours earlier”','“Rate this flip 1–10, be honest”'],src:'rules'}}
async function aiCoach(p,extra){
 if(!AI)return ruleCoach(p);
 const ps=byDate().slice(-12).map(q=>({title:q.title,date:new Date(q.date).toISOString().slice(0,10),views:q.views,likes:q.likes,comments:q.comments,shares:q.shares,saves:q.saves,avgWatchPct:q.avgWatch!=null?Math.round(q.avgWatch*100):null,experiment:q.exp}));
 const prompt=`You are Postlore's AI creator coach: a witty, chronically-online Gen Z best friend who genuinely knows TikTok strategy. ${S.user.roast?'Light roast is welcome, never personally insulting.':'No roasting: be warm and plain.'}
Creator niche: ${S.user.niche}. Goals: ${S.user.goals.join(', ')}. Biggest struggle: ${S.user.struggle}. Posting goal: ${S.user.freq}/week.
Recent posts (oldest first): ${JSON.stringify(ps)}
Post to analyze: ${JSON.stringify({title:p.title,views:p.views,likes:p.likes,comments:p.comments,shares:p.shares,saves:p.saves,avgWatchPct:p.avgWatch!=null?Math.round(p.avgWatch*100):null,retentionCurveDeciles:p.curve?p.curve.map(v=>Math.round(v*100)):null,baselineMedianViews:baseFor(p)})}
${extra?'Script/transcript provided by the creator:\n'+extra.slice(0,4000):''}
Use only the numbers given; never invent metrics. If data is missing, say so.
Reply with only JSON: {"summary":"1-2 sentence humorous summary","worked":["..."],"improve":["..."],"recs":[{"title":"short imperative","why":"evidence with a number"}],"hooks":["3 suggested hooks or experiments"]}. 1-3 recs.`;
 try{const r=await AI(prompt,{modelTier:'default'});const j=parseJSON(r.text);j.src='ai';return j}catch(e){if(e&&e.code==='not_granted')AI=null;const j=ruleCoach(p);j.err=true;return j}
}

/* ===== Coach result renderer (lines 426-429) ===== */
function coachHTML(j,p){return `<div class="card lav"><p class="small" style="font-weight:800;margin:0 0 4px">${j.src==='ai'?'CLAUDE COACH':'RULE-BASED COACH'}${j.err?' · AI unavailable, showing rules':''}</p><p class="h2" style="font-size:22px;text-transform:none;margin:0">${esc(j.summary)}</p></div>
 <div class="card" style="margin-top:8px"><p class="h3">What worked</p><ul class="small" style="margin:6px 0 0;padding-left:18px">${(j.worked||[]).map(x=>`<li>${esc(x)}</li>`).join('')}</ul><p class="h3" style="margin-top:12px">What could improve</p><ul class="small" style="margin:6px 0 0;padding-left:18px">${(j.improve||[]).map(x=>`<li>${esc(x)}</li>`).join('')}</ul></div>
 <div class="list" style="margin-top:8px">${(j.recs||[]).slice(0,3).map((r,i)=>`<div class="card soft"><p class="h3">${esc(r.title)}</p><p class="small" style="margin:4px 0 10px">${esc(r.why)}</p><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn sm" data-act="accept" data-t="${esc(r.title)}">${ic('target',16)} Accept as challenge</button><button class="btn sm ghost" data-act="saverec" data-t="${esc(r.title)}" data-w="${esc(r.why)}">${ic('save',16)} Save</button></div></div>`).join('')}</div>
 ${(j.hooks||[]).length?`<div class="card pink" style="margin-top:8px"><p class="h3">Hooks &amp; experiments to try</p><ul class="small" style="margin:6px 0 0;padding-left:18px">${j.hooks.map(x=>`<li>${esc(x)}</li>`).join('')}</ul></div>`:''}`}

/* ===== Upload view, manual form, number parser, script sheet (lines 431-464) ===== */
/* upload */
function vUpload(){
 return topBar()+`<h1 class="disp" style="margin:8px 0 6px">Add to<br>the lore</h1><p class="mute" style="margin:0 0 18px">Four ways in. Every save keeps a snapshot so you can see how a post moves over time.</p>
 <div class="cols"><div class="list">
 <button class="idea" data-act="why" data-v="tiktok"><span class="ic" style="background:#111;color:#fff">${ic('sync',20)}</span><span class="grow"><span class="h3" style="display:block">TikTok sync</span><span class="small mute">Not connected · needs approved TikTok developer access</span></span>${ic('lock',18)}</button>
 <label class="idea" style="cursor:pointer"><span class="ic" style="background:var(--lav)">${ic('img',20)}</span><span class="grow"><span class="h3" style="display:block">Screenshot upload</span><span class="small mute">${AI&&AIimg?'Drop a TikTok Studio screenshot. Claude reads the numbers, you confirm.':'Pick a screenshot, then type the numbers you see (AI vision isn\'t available in this view).'}</span></span>${ic('upload',20)}<input type="file" accept="image/*" hidden data-act-change="shot"></label>
 <button class="idea" data-act="manual"><span class="ic" style="background:var(--lime)">${ic('edit',20)}</span><span class="grow"><span class="h3" style="display:block">Manual entry</span><span class="small mute">Add a post or update an existing one's numbers</span></span>${ic('arrow',20)}</button>
 <button class="idea" data-act="script"><span class="ic" style="background:var(--pink)">${ic('film',20)}</span><span class="grow"><span class="h3" style="display:block">Video or script analysis</span><span class="small mute">Attach the video for playback; paste the script for hook, pacing and payoff feedback</span></span>${ic('arrow',20)}</button>
 </div><div>
 <section class="card soft" style="margin-top:12px"><div class="row"><span class="h2 grow" style="font-size:22px">Demo lab</span><span class="demo">sample data only</span></div><p class="small" style="margin:6px 0 12px">Feed the Lore engine a scenario and watch the mascot react. These add or change sample posts, and the engine judges them by the same rules as real data.</p>
 <div class="chips">${[['viral','Post goes viral'],['flop','Post flops'],['exp','Run an experiment'],['ghost','Ghost for a week'],['bounce','Stage a comeback'],['milestone','Hit a milestone'],['newbie','Start from zero']].map(([k,l])=>`<button class="pill" data-act="sim" data-v="${k}">${l}</button>`).join('')}</div>
 <button class="btn sm ghost" style="margin-top:12px" data-act="reset">Reset demo data</button></section>
 <section class="sec"><h2 class="h2" style="margin-bottom:10px">Recent imports</h2>${S.posts.filter(p=>p.src!=='demo').length?S.posts.filter(p=>p.src!=='demo').sort((a,b)=>b.date-a.date).slice(0,5).map(p=>`<button class="pcard" data-act="post" data-id="${p.id}" style="margin-bottom:8px"><div class="thumb">${thumb(p,false)}</div><div><span class="h3" style="display:block">${esc(p.title)}</span><span class="small mute">${srcLabel(p)} · ${ago(p.date)}</span></div><span class="big">${fmt(p.views)}</span></button>`).join(''):empty('No imports yet.','Your receipts will show up here.')}</section>
 </div></div>`;
}
function manualForm(p,pre={}){const v=k=>pre[k]??(p?p[k]:'');const dt=new Date(pre.date||(p?p.date:now()));const local=new Date(dt-dt.getTimezoneOffset()*6e4).toISOString().slice(0,16);
 return `<div class="sheethead"><h2 class="h2">${p?'Update metrics':pre.src==='screenshot'?'Confirm what I read':'Manual entry'}</h2><button class="iconbtn" data-act="close" aria-label="Close">${ic('x')}</button></div>
 ${pre.src==='screenshot'?`<p class="note">${pre.ai?'Read by Claude from your screenshot. Check every number; blank means it wasn\'t visible.':'Type the numbers from your screenshot. Leave anything you can\'t see blank.'}</p>`:''}
 <form id="mf" data-id="${p?p.id:''}" data-src="${esc(pre.src||'manual')}">
 ${p?'':`<label class="f" for="f-up">Or update an existing post</label><select class="in" id="f-up" data-act-change="pickpost"><option value="">New post</option>${byDate().reverse().map(q=>`<option value="${q.id}">${esc(q.title)}</option>`).join('')}</select>`}
 <label class="f" for="f-t">Title or hook</label><input class="in" id="f-t" name="title" required maxlength="80" value="${esc(v('title'))}">
 <label class="f" for="f-d">Posted</label><input class="in" id="f-d" name="date" type="datetime-local" value="${local}">
 <div class="fg">${[['views','Views'],['likes','Likes'],['comments','Comments'],['shares','Shares'],['saves','Saves']].map(([k,l])=>`<div><label class="f" for="f-${k}">${l}</label><input class="in" id="f-${k}" name="${k}" inputmode="numeric" pattern="[0-9,.kKmM]*" value="${v(k)===''||v(k)==null?'':v(k)}" ${k==='views'?'required':''}></div>`).join('')}<div><label class="f" for="f-w">Avg watch % <span class="mute">(optional)</span></label><input class="in" id="f-w" name="avgWatch" inputmode="decimal" value="${pre.avgWatch!=null?pre.avgWatch:p&&p.avgWatch!=null?Math.round(p.avgWatch*100):''}"></div></div>
 <label class="f" for="f-u">TikTok link <span class="mute">(optional)</span></label><input class="in" id="f-u" name="url" type="url" placeholder="https://www.tiktok.com/@you/video/..." value="${esc(v('url')||'')}">
 <label class="tog" style="border:0"><span><b>This was an experiment</b><br><span class="small mute">New format or strategy. Judged as data, never as a flop.</span></span><input type="checkbox" name="exp" ${v('exp')?'checked':''} style="width:22px;height:22px"></label>
 <button class="btn block" type="submit" style="margin-top:8px">${p?'Save snapshot':'Add to the lore'}</button></form>`}
const num=s=>{if(s==null||s==='')return null;s=String(s).trim().replace(/,/g,'');const m=s.match(/^([\d.]+)\s*([kKmM]?)$/);if(!m)return null;return Math.round(parseFloat(m[1])*(m[2].toLowerCase()==='k'?1e3:m[2].toLowerCase()==='m'?1e6:1))};
function scriptSheet(){return `<div class="sheethead"><h2 class="h2">Video &amp; script analysis</h2><button class="iconbtn" data-act="close" aria-label="Close">${ic('x')}</button></div>
 <label class="f" for="s-p">Which post?</label><select class="in" id="s-p">${byDate().reverse().map(q=>`<option value="${q.id}">${esc(q.title)}</option>`).join('')}</select>
 <label class="f" for="s-v">Video file <span class="mute">(optional, for playback beside your retention curve)</span></label><input class="in" id="s-v" type="file" accept="video/*" style="padding:10px">
 <p class="note" style="margin-top:8px">Frame-by-frame video analysis isn't available in this build. Paste your script or transcript below and the coach will review hook, pacing, storytelling, payoff and call to action against your numbers.</p>
 <label class="f" for="s-t">Script or transcript</label><textarea class="in" id="s-t" placeholder="0:00 “I paid four dollars for this blazer...”"></textarea>
 <button class="btn block" style="margin-top:12px" data-act="runscript">${ic('spark',18)} Investigate the plot</button><div id="coachbox" style="margin-top:12px"></div>`}


/* ===== "Why is this locked" sheet, used by TikTok sync (lines 534-535) ===== */
const WHY={tiktok:['TikTok login isn\'t live yet','Real sync uses TikTok\'s official Login Kit and Display API. That needs a registered developer app, TikTok\'s approval and a server to keep credentials safe, which this build doesn\'t have. Postlore never fakes a successful login. Until then, use the demo, screenshot upload or manual entry.'],link:['No link on sample posts','Sample posts aren\'t real TikToks, so there\'s nothing to open. Posts you add with a TikTok link get a working “Open on TikTok” button.']};
function whySheet(v){let t,b;if(WHY[v])[t,b]=WHY[v];else if(v.startsWith('locked:')){const s=STATES[v.slice(7)];t=s.n+' is locked';b='How to unlock it: '+s.how}else if(v.startsWith('ward:')){const a=ACH.find(x=>x.id===v.slice(5));t='Locked item';b=`Unlock with the “${a.n}” achievement: ${a.d.toLowerCase()}.`}return `<div class="sheethead"><h2 class="h2">${esc(t)}</h2><button class="iconbtn" data-act="close" aria-label="Close">${ic('x')}</button></div><p>${esc(b)}</p><button class="btn block" data-act="close">Got it</button>`}

/* ===== addPost (line 537) ===== */
function addPost(o){const p={id:'u'+now().toString(36)+Math.floor(Math.random()*1e3),title:o.title||'Untitled',caption:o.caption||'',date:o.date||now(),views:o.views||0,likes:o.likes||0,comments:o.comments||0,shares:o.shares||0,saves:o.saves||0,avgWatch:o.avgWatch??null,curve:o.curve||null,traffic:o.traffic||null,exp:!!o.exp,hue:S.posts.length,src:o.src||'manual',url:o.url||'',snaps:[]};S.posts.push(p);return p}

/* ===== Click actions used by Upload (excerpt of the A={...} map, lines 564-566, 570) ===== */
const UPLOAD_ACTIONS={
 script:()=>openLayer(scriptSheet),
 runscript:async()=>{const id=$('#s-p').value,p=S.posts.find(x=>x.id===id),f=$('#s-v').files[0],txt=$('#s-t').value.trim();if(f){VID[id]=URL.createObjectURL(f)}if(txt)p.script=txt.slice(0,4000);save();if(!txt){toast(f?'Video attached for playback on the post.':'Paste a script first. I can\'t read minds. Yet.');return}const box=$('#coachbox');box.innerHTML=`<div class="card lav"><b>Investigating the plot...</b></div>`;let j;if(AI)j=await aiCoach(p,txt);else{j=ruleCoach(p);const first=txt.split(/[.!?\n]/)[0]||'';j.improve.unshift(first.split(' ').length>12?`Your first line is ${first.split(' ').length} words. Aim for under 10 before the first cut.`:'Opening line is tight. Good.');}box.innerHTML=coachHTML(j,p)},
 manual:()=>openLayer(()=>manualForm(null)),editpost:t=>{const p=S.posts.find(x=>x.id===t.dataset.id);openLayer(()=>manualForm(p))},
why:t=>openLayer(()=>whySheet(t.dataset.v)),
};

/* ===== Change handler: screenshot upload + pick existing post (lines 585-591; the unrelated "cmp" branch is commented out) ===== */
document.addEventListener('change',async e=>{const t=e.target,a=t.dataset.actChange;
 // if(a==='cmp'){S.ui.cmp[+t.dataset.i]=t.value;save();openLayer(fullAnalytics,true)}
 if(a==='pickpost'&&t.value){const p=S.posts.find(x=>x.id===t.value);openLayer(()=>manualForm(p))}
 if(a==='shot'){const f=t.files[0];t.value='';if(!f)return;if(!(AI&&AIimg)){openLayer(()=>manualForm(null,{src:'screenshot'}));return}
  openLayer(()=>`<div class="card lav" style="text-align:center"><div style="height:130px">${mascot({state:'lab',...S.user.mascot,scene:false})}</div><b>Collecting the receipts...</b><p class="small">Claude is reading your screenshot.</p></div>`);
  try{const r=await AI('This is a TikTok Studio / analytics screenshot. Extract only numbers that are clearly visible. Reply with only JSON: {"title":string|null,"views":number|null,"likes":number|null,"comments":number|null,"shares":number|null,"saves":number|null,"avg_watch_pct":number|null}. Convert 12.3K to 12300. Use null for anything not visible. Never guess.',{images:[f],modelTier:'default'});const j=parseJSON(r.text);openLayer(()=>manualForm(null,{src:'screenshot',ai:1,title:j.title||'',views:j.views,likes:j.likes,comments:j.comments,shares:j.shares,saves:j.saves,avgWatch:j.avg_watch_pct}))}catch(err){toast('Couldn\'t read that one. Type the numbers instead.');openLayer(()=>manualForm(null,{src:'screenshot'}))}}
});

/* ===== Submit handler, manual/screenshot form branch only (lines 592-595) ===== */
document.addEventListener('submit',e=>{e.preventDefault();const f=e.target;
 if(f.id==='mf'){const d=new FormData(f),g=k=>num(d.get(k)),views=g('views');if(views==null){toast('Views needs a number, bestie.');return}const w=d.get('avgWatch')?parseFloat(d.get('avgWatch'))/100:null,o={title:String(d.get('title')).trim(),date:d.get('date')?+new Date(d.get('date')):now(),views,likes:g('likes')||0,comments:g('comments')||0,shares:g('shares')||0,saves:g('saves')||0,avgWatch:w!=null&&!isNaN(w)?Math.min(1,w):null,exp:!!d.get('exp'),url:/^https:\/\//.test(d.get('url')||'')?d.get('url'):''};
  if(f.dataset.id){const p=S.posts.find(x=>x.id===f.dataset.id);p.snaps.push({t:now(),views:p.views,likes:p.likes});Object.assign(p,o);if(o.avgWatch==null)p.avgWatch=p.avgWatch;toast('Snapshot saved. The receipts are filed.')}else{addPost({...o,src:f.dataset.src});toast('Added to the lore.')}
  closeLayer();save();render()}
});

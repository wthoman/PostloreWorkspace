/* Standalone shell for the Postlore Upload screen.
   Replaces the original app's router/render with an Upload-only version.
   The action entries marked "verbatim" are copied from the original A={...} map. */

const drawFigs=()=>{}; // charts belong to other screens; openLayer() still calls this

function render(){
 S.route='upload';
 $('#root').innerHTML=`<main class="app">${vUpload()}</main>`;
 save();
 if(layer)openLayer(layer.fn,true);
}
// sim() ends with go('home'); in this build every route is Upload.
function go(){closeLayer();render();window.scrollTo(0,0)}

const A={
 ...UPLOAD_ACTIONS,
 // "Recent imports" opened the full post breakdown (charts, other screens). Here it opens the edit form.
 post:t=>{const p=S.posts.find(x=>x.id===t.dataset.id);if(p)openLayer(()=>manualForm(p))},
 /* verbatim */
 notifs:()=>{openLayer(()=>`<div class="sheethead"><h2 class="h2">Notifications</h2><button class="iconbtn" data-act="close" aria-label="Close">${ic('x')}</button></div><div class="list">${S.notifs.length?S.notifs.map(n=>`<div class="card ${n.r?'':'soft'}"><p style="margin:0;font-weight:700">${esc(n.txt)}</p><span class="small mute">${ago(n.t)}</span></div>`).join(''):empty('All quiet.','Suspiciously quiet.')}</div>`);S.notifs.forEach(n=>n.r=true);save();document.querySelector('.dot')?.remove()},
 close:closeLayer,scrim:(t,e)=>{if(e.target===t)closeLayer()},
 accept:t=>{S.challenges.push({id:'c'+now(),title:t.dataset.t,start:now(),need:2,kind:'rec'});save();toast('Challenge accepted. Your next 2 posts are the test.');t.disabled=true;t.textContent='Accepted'},
 saverec:t=>{S.saved.unshift({t:t.dataset.t,w:t.dataset.w,at:now()});save();toast('Saved. Future you says thanks.');t.disabled=true;t.textContent='Saved'},
 sim:t=>sim(t.dataset.v),reset:()=>{const keep=S.onboarded;S=demoData();S.onboarded=keep;S.route=keep?'home':'welcome';closeLayer();toast('Demo reset. Fresh lore.');render()},
};
/* verbatim event wiring (582-583) */
document.addEventListener('click',e=>{const t=e.target.closest('[data-act]');if(!t||t.tagName==='SELECT'||t.tagName==='INPUT')return;const f=A[t.dataset.act];if(f){if(t.dataset.act!=='scrim')e.preventDefault();f(t,e)}});
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&layer)closeLayer()});

render();

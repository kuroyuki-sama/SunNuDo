const $ = (s) => document.querySelector(s);
const picker = $('#picker'), title = $('#title'), cards = $('#cards');
function nui(name, data = {}) { return fetch(`https://${GetParentResourceName()}/${name}`, { method:'POST', headers:{'Content-Type':'application/json; charset=UTF-8'}, body:JSON.stringify(data) }).catch(()=>{}); }
function render(m){ title.textContent=m.title||'근무복 선택'; cards.innerHTML=(m.options||[]).map(o=>`<button class="card ${m.current===o.id?'current':''}" data-style="${o.id}">${m.current===o.id?'<div class="currentMark">현재 선택</div>':''}<div class="badge">${o.icon||'•'}</div><div class="ct">${o.title||o.id}</div><div class="cd">${o.desc||''}</div></button>`).join(''); document.querySelectorAll('.card').forEach(el=>el.addEventListener('click',()=>nui('select',{style:el.dataset.style})));}
window.addEventListener('message',(e)=>{const m=e.data||{}; if(m.action==='open'){render(m); picker.classList.remove('hidden')} if(m.action==='close') picker.classList.add('hidden')});
$('#close').addEventListener('click',()=>nui('close'));
window.addEventListener('keydown',(e)=>{if(e.key==='Escape') nui('close')});

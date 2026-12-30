/* Francikallos synthetic demo adapter. Never use in production. All state local, all network blocked. */
(() => {
  const PREFIX='francikallos-demo-secure-v3:', STORE=PREFIX+'db';
  const id=(n)=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
  const A=id(1),B=id(2),C=id(3),W=id(11),W2=id(12),DRAFT=id(13),HIST=id(14),BL=id(21),BL2=id(22),BH=id(24),EX=id(31),PLAN=id(41),PT=id(99);
  const K1='a'.repeat(64),K2='b'.repeat(64);
  const now=()=>new Date().toISOString();
  const day=(delta=0)=>new Date(Date.now()+delta*86400000).toISOString();
  const demoGif='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
  const baseClient=(i,name)=>({id:i,name,level:'Intermédio',location:'Em casa',frequency:'3× por semana',created_at:day(-60),is_active:true,email:'demo-'+i.slice(-2)+'@example.invalid',dob:'1990-12-30',notes:'Ficha fictícia; nunca usar dados reais',injuries:'Informação reservada de demonstração',access_token:'LEGACY_DEMO_'+i.slice(-2),goals:'Força',equipment:['Peso corporal']});
  const wk=(i,c,title,status,d=-5)=>({id:i,client_id:c,title,status,day:'Treino',week:'Semana de teste',notes:'Plano de demonstração',created_at:day(d),duration:'30 min'});
  const block=(i,w,name,content)=>({id:i,workout_id:w,name,content,duration:'10 min',sort_order:0,has_score:true,score_label:'Repetições',timer_type:'countdown',timer_duration:1,created_at:day(-5)});
  function seed(){return {clients:[baseClient(A,'Atleta Alfa (teste)'),baseClient(B,'Atleta Beta (teste)'),{...baseClient(C,'Atleta Inativo (teste)'),is_active:false}],workouts:[wk(W,A,'Treino Alfa — força','sent'),wk(W2,B,'Treino Beta — técnica','sent'),wk(DRAFT,A,'Rascunho Alfa — reservado','prep'),wk(HIST,A,'Treino Alfa anterior','done',-20)],blocks:[block(BL,W,'Bloco de força','3 × 8 Push-Up'),block(BL2,W2,'Bloco técnico','3 × 10 Squat'),block(BH,HIST,'Bloco de força','3 × 8 Push-Up')],scores:[{id:id(61),client_id:A,workout_id:HIST,block_id:BH,label:'Repetições',value:'7',recorded_at:day(-19)}],completions:[{id:id(62),workout_id:HIST,completed_at:day(-19),difficulty:'adequate',effort:7,discomfort:false,movement_difficulty:false,feedback_comment:'Exemplo histórico'}],exercise_library:[{id:EX,name:'Push-Up',category:'Strength',level:'Iniciante',equipment:['Peso corporal'],primary_muscles:['Peito'],secondary_muscles:['Tríceps'],instructions:'Imagem ilustrativa de teste; não é uma demonstração de exercício.',gif_url:demoGif,is_active:true}],videos:[],exercises:[],workout_templates:[],client_intakes:[],pending_client_intakes:[{id:id(71),full_name:'Atleta Novo (teste)',email:'novo@example.invalid',status:'pending',submitted_at:now(),received_at:now(),answers:{'Data de nascimento':'1990-12-30','Qual é o teu nível de compromisso neste momento?':'9','Peso (kg)':'70','Altura (cm)':'170','Qual é o teu principal objetivo?':'Força'}}],plans:[{block_id:BL,workout_id:W,locked_at:null,plan:[{id:PLAN,library_id:EX,name:'Push-Up',sets:2,rest:60,target:'8 reps',note:'Controlo do movimento',fields:['reps','rpe']}],logs:[]},{block_id:BH,workout_id:HIST,locked_at:day(-19),plan:[{id:id(42),library_id:EX,name:'Push-Up',sets:2,rest:60,target:'8 reps',note:'Controlo',fields:['reps','rpe']}],logs:[{exercise_id:id(42),set_no:1,values:{reps:7,rpe:8},recorded_at:day(-19)},{exercise_id:id(42),set_no:2,values:{reps:8,rpe:7},recorded_at:day(-19)}]}],keys:{[A]:{key:K1,issued_at:now()},[B]:{key:K2,issued_at:now()}}};}
  const read=()=>{try{return JSON.parse(localStorage.getItem(STORE))||seed()}catch(_){return seed()}};
  const write=db=>localStorage.setItem(STORE,JSON.stringify(db));
  if(!localStorage.getItem(STORE))write(seed());
  const secure=()=>new URLSearchParams(location.hash.slice(1)).has('fc1')||new URLSearchParams(location.search).has('t');
  if(!secure())localStorage.setItem(PREFIX+'session',JSON.stringify({access_token:'demo-pt',refresh_token:'demo-refresh',expires_at:Date.now()+86400000,user:{id:PT,email:'pt@example.invalid'}}));
  function link(k){return location.origin+location.pathname+'#fc1='+k;}
  function navigate(url){location.href=url; if(location.hash)location.reload();}
  const error=(message,code='42501')=>({code,message});
  const reply=(data,status=200)=>new Response(status===204?null:JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
  const deny=(m='Acesso indisponível.')=>reply(error(m),403);
  const field=(o,keys)=>Object.fromEntries(keys.split(' ').map(k=>[k,o[k]]));
  function visible(db,c){return db.workouts.filter(w=>w.client_id===c.id&&['sent','done'].includes(w.status))}
  function owner(db,key){const i=Object.keys(db.keys).find(i=>db.keys[i].key===key&&!db.keys[i].revoked_at);return db.clients.find(c=>c.id===i&&c.is_active&&/^[a-f0-9]{64}$/.test(key||''))}
  const snapBlock=(db,b)=>({...field(b,'name duration content video_url timer_type timer_duration timer_interval timer_work timer_rest timer_rounds has_score score_label sort_order'),fc1_plan:structuredClone(db.plans.find(p=>p.block_id===b.id)?.plan||[])});
  const snapWorkout=(db,w)=>db.blocks.filter(b=>b.workout_id===w.id).sort((a,b)=>(a.sort_order||0)-(b.sort_order||0)).map(b=>snapBlock(db,b));
  const meta=w=>field(w,'title day week duration notes');
  const copyNewBlock=(db,w,data,order)=>{
    const {id:ignore,fc1_plan:plan=[],...b}=data;
    if(plan.length&&w.status!=='prep')throw Error('As prescrições copiadas só podem ser adicionadas a treinos em preparação.');
    const bid=crypto.randomUUID();db.blocks.push({...b,id:bid,workout_id:w.id,sort_order:order,created_at:now()});
    if(plan.length)db.plans.push({block_id:bid,workout_id:w.id,locked_at:null,plan:plan.map(e=>({...e,id:crypto.randomUUID()})),logs:[]});
    return bid;
  };
  function saveWorkout(db,p){
    if(!p.p_meta?.title?.trim()||!Array.isArray(p.p_blocks))throw Error('Dados de treino inválidos.');
    let w=db.workouts.find(x=>x.id===p.p_workout);
    if(p.p_workout&&(!w||w.client_id!==p.p_client))throw Error('Treino indisponível.');
    if(!w){if(!db.clients.some(c=>c.id===p.p_client&&c.is_active))throw Error('Cliente indisponível.');w={id:crypto.randomUUID(),client_id:p.p_client,status:'prep',created_at:now()};db.workouts.push(w);}
    Object.assign(w,p.p_meta);
    const keep=new Set();
    p.p_blocks.forEach((b,i)=>{
      if(b.id){const existing=db.blocks.find(x=>x.id===b.id&&x.workout_id===w.id);if(!existing||keep.has(b.id)||(b.fc1_plan||[]).length)throw Error('Bloco inválido.');const {fc1_plan,...data}=b;Object.assign(existing,data,{sort_order:i});keep.add(b.id);}
      else{keep.add(copyNewBlock(db,w,b,i));}
    });
    const removed=db.blocks.filter(b=>b.workout_id===w.id&&!keep.has(b.id));
    if(removed.some(b=>db.plans.some(r=>r.block_id===b.id)||db.scores.some(r=>r.block_id===b.id)))throw Error('O bloco tem resultados ou prescrição protegida.');
    db.blocks=db.blocks.filter(b=>b.workout_id!==w.id||keep.has(b.id));
    return w.id;
  }
  function bundle(db,c){const w=visible(db,c),ids=new Set(w.map(x=>x.id)),blocks=db.blocks.filter(b=>ids.has(b.workout_id)),bid=new Set(blocks.map(b=>b.id));c.last_seen_at=now();write(db);return {client:field(c,'id name level location frequency is_active'),workouts:w,blocks,completions:db.completions.filter(x=>ids.has(x.workout_id)),scores:db.scores.filter(s=>s.client_id===c.id&&(!s.workout_id||ids.has(s.workout_id))&&(!s.block_id||bid.has(s.block_id))),videos:db.videos,exercise_library:db.exercise_library.filter(e=>e.is_active)}}
  // Mock only: any other origin or operation is refused. No real fetch is used.
  window.fetch=async (input,opts={})=>{
    const url=new URL(typeof input==='string'?input:input.url,location.origin);
    if(url.origin!=='https://francikallos-demo.invalid')throw Error('Rede externa bloqueada na demonstração');
    const db=read(),pt=new Headers(opts.headers||{}).get('Authorization')==='Bearer demo-pt';
    const method=opts.method||'GET',body=opts.body?JSON.parse(opts.body):{};
    if(url.pathname.startsWith('/auth/'))return reply({access_token:'demo-pt',refresh_token:'demo-refresh',expires_in:86400,user:{id:PT,email:'pt@example.invalid'}});
    if(!url.pathname.startsWith('/rest/v1/'))return deny();
    const path=url.pathname.slice('/rest/v1/'.length);
    if(path.startsWith('rpc/')){
      const n=path.slice(4),p=body;
      if(n.startsWith('fc1_client_')){
        const c=owner(db,p.p_key);if(!c||p.p_client&&p.p_client!==c.id)return deny();
        const ws=visible(db,c),ids=new Set(ws.map(w=>w.id));
        if(n==='fc1_client_bundle')return reply(bundle(db,c));
        if(n==='fc1_client_poll')return reply({client_id:c.id,workouts:ws.map(w=>field(w,'id status')),completions:db.completions.filter(x=>ids.has(x.workout_id)).map(x=>field(x,'workout_id'))});
        if(n==='fc1_client_get')return reply(db.plans.filter(r=>ids.has(r.workout_id)));
        if(n==='fc1_client_save_score'){
          const b=db.blocks.find(x=>x.id===p.p_block&&x.workout_id===p.p_workout&&x.has_score);
          if(!b||!ids.has(p.p_workout)||typeof p.p_value!=='string'||!p.p_value.trim()||p.p_value.length>200)return deny('Score indisponível.');
          const s={id:crypto.randomUUID(),client_id:c.id,workout_id:p.p_workout,block_id:p.p_block,label:b.score_label||'Score',value:p.p_value.trim(),recorded_at:now()};db.scores.push(s);write(db);return reply(s.id);
        }
        if(n==='fc1_client_save_set'){
          const r=db.plans.find(x=>x.block_id===p.p_block&&ids.has(x.workout_id)),e=r?.plan.find(x=>x.id===p.p_exercise);
          if(!r||!e||r.locked_at||ws.find(w=>w.id===r.workout_id)?.status!=='sent'||!Number.isInteger(p.p_set)||p.p_set<1||p.p_set>e.sets)return deny('Série indisponível.');
          const l={exercise_id:e.id,set_no:p.p_set,values:p.p_values,recorded_at:now()};r.logs=r.logs.filter(x=>x.exercise_id!==e.id||x.set_no!==p.p_set);r.logs.push(l);write(db);return reply(l);
        }
        if(n==='fc1_client_complete'){
          const w=ws.find(x=>x.id===p.p_workout);if(!w)return deny();
          if(w.status==='done'||db.completions.some(x=>x.workout_id===w.id))return reply({already_done:true});
          const comp={id:crypto.randomUUID(),workout_id:w.id,completed_at:now(),...p.p_feedback};db.completions.push(comp);w.status='done';db.plans.filter(x=>x.workout_id===w.id).forEach(x=>x.locked_at=now());write(db);return reply({already_done:false,id:comp.id});
        }
        return deny();
      }
      if(!pt)return deny('Acesso reservado ao PT.');
      if(n==='fc1_pt_get')return reply(db.plans);
      if(['fc1_pt_save_workout','fc1_pt_copy_workout','fc1_pt_copy_block','fc1_pt_save_template'].includes(n)){
        try{
          let wid;
          if(n==='fc1_pt_save_workout')wid=saveWorkout(db,p);
          if(n==='fc1_pt_copy_workout'){
            const w=db.workouts.find(x=>x.id===p.p_source);if(!w)throw Error('Treino indisponível.');
            wid=saveWorkout(db,{p_client:p.p_client,p_meta:{...meta(w),title:p.p_title||w.title+' (cópia)'},p_blocks:snapWorkout(db,w)});
          }
          if(n==='fc1_pt_copy_block'){
            const b=db.blocks.find(x=>x.id===p.p_source);if(!b)throw Error('Bloco indisponível.');
            if(!p.p_target)wid=saveWorkout(db,{p_client:p.p_client,p_meta:{title:p.p_title||'Treino com bloco copiado',notes:''},p_blocks:[snapBlock(db,b)]});
            else{
              const w=db.workouts.find(x=>x.id===p.p_target&&x.client_id===p.p_client&&x.status==='prep');if(!w)throw Error('Seleciona um treino em preparação.');
              const order=Math.max(-1,...db.blocks.filter(b=>b.workout_id===w.id).map(b=>b.sort_order||0))+1;copyNewBlock(db,w,snapBlock(db,b),order);wid=w.id;
            }
          }
          if(n==='fc1_pt_save_template'){
            const w=db.workouts.find(x=>x.id===p.p_source);if(!w)throw Error('Treino indisponível.');wid=crypto.randomUUID();
            db.workout_templates.push({id:wid,owner_id:PT,name:p.p_name,...field(w,'day week duration notes'),blocks:snapWorkout(db,w),created_at:now(),updated_at:now(),is_favorite:false});
          }
          write(db);return reply(wid);
        }catch(e){return deny(e.message);}
      }
      if(n==='fc1_pt_link_status')return reply(db.clients.map(c=>({client_id:c.id,is_active:c.is_active,issued_at:db.keys[c.id]?.issued_at,revoked_at:db.keys[c.id]?.revoked_at})));
      if(n==='fc1_pt_issue_key'){
        if(!db.clients.some(c=>c.id===p.p_client&&c.is_active))return deny();
        const key=Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,'0')).join('');db.keys[p.p_client]={key,issued_at:now()};write(db);return reply(key);
      }
      if(n==='fc1_pt_revoke_key'){if(db.keys[p.p_client])db.keys[p.p_client].revoked_at=now();write(db);return reply(null)}
      if(n==='fc1_pt_save_plan'){const b=db.blocks.find(x=>x.id===p.p_block);if(!b)return deny();let r=db.plans.find(x=>x.block_id===b.id);if(r?.logs.length||r?.locked_at)return deny('Prescrição protegida.');if(!r){r={block_id:b.id,workout_id:b.workout_id,locked_at:null,logs:[]};db.plans.push(r)}r.plan=p.p_plan;write(db);return reply(r);}
      if(n==='approve_pending_client_intake'){const x=db.pending_client_intakes.find(i=>i.id===p.p_id&&i.status==='pending');if(!x)return deny();const cid=crypto.randomUUID();db.clients.push({...baseClient(cid,x.full_name),email:x.email,dob:x.answers['Data de nascimento'],weight:70,height:170}); db.client_intakes.push({id:crypto.randomUUID(),client_id:cid,age:new Date().getFullYear()-1990-(new Date().getMonth()<11||(new Date().getMonth()===11&&new Date().getDate()<30)?1:0),commitment:9,submitted_at:now()});x.status='approved';x.approved_client_id=cid;write(db);return reply(cid);}
      return deny('Operação fora da demonstração.');
    }
    if(!pt)return deny('Acesso direto bloqueado.');
    if(!Array.isArray(db[path]))return deny('Tabela fora da demonstração.');
    let rows=db[path].filter(x=>[...url.searchParams].every(([k,v])=>v.startsWith('eq.')?String(x[k])===v.slice(3):v.startsWith('in.(')?v.slice(4,-1).split(',').includes(String(x[k])):true));
    if(method==='GET')return reply(rows);
    if(method==='PATCH'){
      if(path==='workouts'&&body.status==='sent'&&rows.some(x=>x.status!=='sent'&&db.plans.some(p=>p.workout_id===x.id)&&(!db.keys[x.client_id]||db.keys[x.client_id].revoked_at||!db.clients.find(c=>c.id===x.client_id)?.is_active)))return deny('Gera primeiro o link seguro do cliente para enviar este treino.');
      rows.forEach(x=>Object.assign(x,body));write(db);return reply(rows);
    }
    if(method==='POST'){let a=(Array.isArray(body)?body:[body]).map(v=>({id:crypto.randomUUID(),created_at:now(),...v}));db[path].push(...a);write(db);return reply(a);}
    if(method==='DELETE'){const ids=new Set(rows.map(x=>x.id));db[path]=db[path].filter(x=>!ids.has(x.id));write(db);return reply(rows);}
    return deny();
  };

  document.addEventListener('DOMContentLoaded',()=>{
    const banner=document.createElement('aside');banner.id='demo-banner';banner.setAttribute('aria-label','Controlos da demonstração');banner.style.cssText='position:relative;z-index:90;background:#c8f54a;color:#131512;padding:10px 12px;font:600 13px system-ui;display:flex;gap:8px;align-items:center;justify-content:center;flex-wrap:wrap';
    banner.innerHTML='<strong>FRANCIKALLOS · AMBIENTE DE TESTE</strong><span>Dados fictícios · apenas neste navegador</span> <button type="button" data-demo="pt">Vista PT</button> <button type="button" data-demo="a">Atleta Alfa</button> <button type="button" data-demo="b">Atleta Beta</button> <button type="button" data-demo="legacy">Link antigo</button> <button type="button" data-demo="reset">Repor teste</button>';
    banner.querySelectorAll('button').forEach(b=>{b.style.cssText='background:#181b18;color:#fff;padding:6px 9px;border:0;border-radius:6px;cursor:pointer';b.addEventListener('click',()=>{const k=b.dataset.demo;if(k==='pt'){location.href=location.origin+location.pathname;return}if(k==='reset'){if(confirm('Repor apenas os dados fictícios deste navegador?')){write(seed());location.href=location.origin+location.pathname;}return}if(k==='legacy'){location.href=location.origin+location.pathname+'?t=LEGACY_DEMO_01';return}const key=read().keys[k==='a'?A:B]?.key;if(key)navigate(link(key));});});
    document.body.prepend(banner);
  });
})();

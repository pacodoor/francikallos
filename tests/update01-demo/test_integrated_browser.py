"""Local Chromium test using only synthetic demo data. Never load a live deployment."""
from pathlib import Path
from functools import partial
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from threading import Thread
from playwright.sync_api import sync_playwright, expect
import json
ROOT=Path(__file__).resolve().parents[2]
class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self,*args): pass
http=ThreadingHTTPServer(('127.0.0.1',0),partial(QuietHandler,directory=str(ROOT)))
Thread(target=http.serve_forever,daemon=True).start()
base=f'http://127.0.0.1:{http.server_port}/secure-links-demo.html'
ID=lambda n: '00000000-0000-4000-8000-'+str(n).zfill(12)
STORE='francikallos-demo-secure-v3:db'
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path='/usr/bin/chromium', args=['--no-sandbox'])
    ctx=browser.new_context(viewport={'width':1280,'height':800})
    externals=[]; exceptions=[]
    def route(r):
        if r.request.url.startswith(base.rsplit('/',1)[0]+'/'): r.continue_()
        else: externals.append(r.request.url);r.abort()
    ctx.route('**/*',route)
    page=ctx.new_page();page.on('pageerror',lambda e: exceptions.append(str(e)));page.on('dialog',lambda d:d.accept())
    page.goto(base);expect(page.locator('#page-dashboard')).to_have_class('page active', timeout=10000)
    page.evaluate('''() => {const db=JSON.parse(localStorage.getItem('francikallos-demo-secure-v3:db'));const e=db.exercise_library[0];for(let i=0;i<70;i++)db.exercise_library.push({...e,id:crypto.randomUUID(),name:'Z Test '+String(i).padStart(2,'0')});db.exercise_library.push({...e,id:crypto.randomUUID(),name:'Skater Jump/ Lateral Bound'});localStorage.setItem('francikallos-demo-secure-v3:db',JSON.stringify(db))}''')
    page.reload();expect(page.locator('#page-dashboard')).to_have_class('page active')
    page.locator('[data-page=library]').click();expect(page.locator('.exercise-list-name')).to_have_count(60);expect(page.locator('#exerciseLibraryList img')).to_have_count(0)
    page.get_by_role('button',name='Mostrar mais').click();expect(page.locator('.exercise-list-name')).to_have_count(72)
    page.locator('#exSearch').fill('lateral bound');expect(page.locator('.exercise-list-name')).to_have_count(1);expect(page.locator('.exercise-list-name')).to_have_text('Skater Jump/ Lateral Bound')
    page.locator('.exercise-list-name').click();expect(page.locator('#playerPreview img')).to_have_count(1);page.evaluate("closeModal('modalPlayer')");expect(page.locator('#playerPreview img')).to_have_count(0)
    print('PASS desktop: list 60/72, show more, alias search, on-demand GIF and cleanup',flush=True)
    page.set_viewport_size({'width':390,'height':844});page.goto(base+'#fc1='+'a'*64);page.reload();expect(page.locator('#cwc-'+ID(11))).to_be_visible(timeout=10000)
    if page.locator('#annualRecap').count() and page.locator('#annualRecap').is_visible(): page.locator('.recap-close').click()
    assert page.locator('#cwc-'+ID(12)).count()==0 and page.locator('#cwc-'+ID(13)).count()==0
    page.locator('#cwc-'+ID(11)+' .cwc-head').click();sets=page.locator('#cwc-'+ID(11)+' .fc1-set');expect(sets).to_have_count(2)
    sets.nth(0).locator('[data-fc1=reps]').fill('8');sets.nth(0).locator('[data-fc1=rpe]').fill('7');sets.nth(0).get_by_role('button',name='Guardar série').click();expect(sets.nth(0)).to_contain_text('Guardada')
    page.reload();expect(page.locator('#cwc-'+ID(11))).to_be_visible();page.locator('#cwc-'+ID(11)+' .cwc-head').click();expect(sets.nth(0)).to_contain_text('Guardada')
    sets.nth(0).get_by_role('button',name='Editar').click();sets.nth(0).locator('[data-fc1=reps]').fill('9');sets.nth(0).get_by_role('button',name='Guardar alterações').click();expect(sets.nth(0)).to_contain_text('9')
    sets.nth(1).locator('[data-fc1=reps]').fill('10');sets.nth(1).get_by_role('button',name='Guardar série').click();expect(sets.nth(1)).to_contain_text('Guardada')
    page.locator('#cbtn-'+ID(11)).click();page.locator('[data-difficulty=adequate]').click();page.locator('.feedback-effort button').nth(6).click();page.get_by_role('button',name='Dificuldade no movimento').click();page.locator('#feedbackComment').fill('Comentário fictício');page.locator('#feedbackSaveBtn').click();expect(page.locator('#cbtn-'+ID(11))).to_be_disabled(timeout=10000)
    db=page.evaluate(f'JSON.parse(localStorage.getItem("{STORE}"))');assert len([c for c in db['completions'] if c['workout_id']==ID(11)])==1;assert len(db['completions'])==2
    assert len(next(x for x in db['plans'] if x['block_id']==ID(21))['logs'])==2
    assert next(x for x in db['plans'] if x['block_id']==ID(21))['locked_at']
    print('PASS mobile: own published workouts, save, reload, edit, complete + feedback, lock and preserve history (mock)',flush=True)
    page.goto(base+'#fc1='+'b'*64);page.reload();expect(page.locator('#cwc-'+ID(12))).to_be_visible();assert page.locator('#cwc-'+ID(11)).count()==0
    page.goto(base+'?t=LEGACY_DEMO_01');expect(page.locator('#clientViewContent')).to_contain_text('novo link seguro');assert page.locator('.cwc').count()==0
    page.goto(base+'#fc1='+'c'*64);expect(page.locator('#clientViewContent')).to_contain_text('Acesso indisponível');assert page.locator('.cwc').count()==0
    print('PASS mobile: distinct Alfa/Beta, legacy and invalid keys blocked (mock)',flush=True)
    assert not exceptions, exceptions
    assert not externals, externals
    print('PASS zero unexpected browser errors or external requests',flush=True)
    browser.close()
http.shutdown()

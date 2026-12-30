from pathlib import Path
import re
s=(Path(__file__).resolve().parents[2] / 'index.html').read_text()
s=re.sub(r"const SURL = '[^']+';", "const SURL = 'https://francikallos-demo.invalid';",s)
s=re.sub(r"const SKEY = '[^']+';", "const SKEY = 'demo-anon';",s)
s=s.replace("const PT_SESSION_KEY='calipt_pt_session_v1';","const PT_SESSION_KEY='francikallos-demo-secure-v3:session';")
s=s.replace("const FC1_LINKS_ENABLED=false;","const FC1_LINKS_ENABLED=true;").replace("const FC1_LEGACY_ALLOWED=true;","const FC1_LEGACY_ALLOWED=false;").replace("const FC1_RELEASE_ENABLED=false;","const FC1_RELEASE_ENABLED=true;")
# No real external notifications or contacts from demo, even if an unexpected UI path is taken.
s=re.sub(r"const ptPhone='[^']+';", "const ptPhone='000000000';",s)
s=re.sub(r"const ptNumber='[^']+';", "const ptNumber='000000000';",s)
s=s.replace("requestNotifPermission();\n  startPolling();","startPolling();")
s=s.replace('window.open(', 'demoSimulatedOpen(')
s=s.replace('function notifyPT(clientName, workoutTitle){', "function demoSimulatedOpen(){toast('Demonstração: não foi enviada nenhuma mensagem.');return null;}\nfunction notifyPT(clientName, workoutTitle){")
s=s.replace("<head>", """<head><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' data: blob:; connect-src 'none'; frame-src 'none'; form-action 'none'; base-uri 'none';">""",1)
s=s.replace('<script>', '<script>\n'+Path(__file__).with_name('demo-backend.js').read_text()+'\n</script>\n<script>',1)
assert 'ngzuhtsxytbalxzrhdxj.supabase.co' not in s
assert 'const FC1_LINKS_ENABLED=true;' in s
Path('secure-links-demo.html').write_text(s)

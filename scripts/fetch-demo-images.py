"""Downloads freely licensed destination photos from Wikimedia Commons and records their credits."""
import json, re, subprocess, urllib.parse, sys, pathlib
out = pathlib.Path(__file__).resolve().parent.parent / 'assets/demo-images'
want = {'puri':'Jagannath Temple Puri','gangasagar':'Kapil Muni temple Gangasagar','baidyanath':'Baidyanath Temple Deoghar','kashi':'Varanasi ghats Ganges boats','ayodhya':'Ayodhya Saryu ghat Ram ki Paidi','chhapiya':'Swaminarayan temple Chhapaiya','train':'Indian Railways LHB coach train','tirupati':'Tirumala Venkateswara temple gopuram','vaishnodevi':'Vaishno Devi Katra bhawan'}
def get(u, *a): return subprocess.run(['curl','-sfL','-m','25','-A','demo-image-fetcher/1.0',u,*a],capture_output=True).stdout
credits = {}
for key, q in want.items():
    u = 'https://commons.wikimedia.org/w/api.php?' + urllib.parse.urlencode(dict(action='query',format='json',generator='search',gsrsearch=q+' filetype:bitmap',gsrnamespace=6,gsrlimit=12,prop='imageinfo',iiprop='url|extmetadata|size',iiurlwidth=1280))
    pages = sorted(json.loads(get(u) or '{}').get('query',{}).get('pages',{}).values(), key=lambda p:p['index'])
    n = 0
    for p in pages:
        i = p['imageinfo'][0]; m = i['extmetadata']; lic = m.get('LicenseShortName',{}).get('value','')
        if not re.match(r'(CC BY|CC0|Public domain)', lic) or i['width'] < i['height']*1.2 or i['width'] < 1200: continue
        f = f'{key}-{n}.jpg'; get(i['thumburl'], '-o', str(out/f))
        if not (out/f).exists(): continue
        credits[f] = dict(title=p['title'], author=re.sub('<[^>]+>','',m.get('Artist',{}).get('value','')).strip()[:80], license=lic, source=i['descriptionurl']); n += 1
        if n == 3: break
    print(key, n)
(out/'credits.json').write_text(json.dumps(credits, indent=1, ensure_ascii=False))

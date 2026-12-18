"""Downloads the recipe photos listed in photos.json, shrinks them to WebP and writes img/ + img/list.txt.
Runs on GitHub Actions (see .github/workflows/photos.yml); the Android build copies img/ into the app,
so the app never contacts the photo host while someone uses it."""
import io, json, os, re, time
import requests
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, 'img')
man = json.load(open(os.path.join(HERE, 'photos.json'), encoding='utf-8'))
width = int(man.get('width', 720))
os.makedirs(OUT, exist_ok=True)
done = failed = 0
for it in man['items']:
    name = it['file']
    if not re.fullmatch(r'[A-Za-z0-9._-]+\.webp', name):
        raise SystemExit('bad file name: ' + name)
    dst = os.path.join(OUT, name)
    if os.path.exists(dst):
        continue
    for attempt in range(3):
        try:
            r = requests.get(it['url'], timeout=40, headers={'User-Agent': 'gunun-menusu-photo-fetch/1.0'})
            r.raise_for_status()
            im = Image.open(io.BytesIO(r.content)).convert('RGB')
            if im.width > width:
                im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
            im.save(dst, 'WEBP', quality=72, method=6)
            done += 1
            break
        except Exception as e:  # network hiccup: try again
            print('retry', name, e)
            time.sleep(3)
    else:
        failed += 1
        print('FAILED', name)
files = sorted(f for f in os.listdir(OUT) if f.endswith('.webp'))
with open(os.path.join(OUT, 'list.txt'), 'w') as f:
    f.write('\n'.join(files) + '\n')
print('new', done, 'failed', failed, 'total', len(files))

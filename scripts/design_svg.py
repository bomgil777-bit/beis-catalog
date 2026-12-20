"""디자인팀 SVG(일러스트레이터 내보내기)를 카탈로그 편집기용으로 바꿉니다.

    python scripts/design_svg.py "G:/공유 드라이브/콘텐츠팀/부산테크노파크beis홍보/자료집/은정수정"

- 여러 SVG를 한 페이지에 넣으므로 class·id 이름 앞에 쪽 이름을 붙여 서로 섞이지 않게 함
- 큰 사진(base64)은 JPG 파일로 빼서 assets/design/ 에 저장 (용량 줄임)
- 편집기가 직접 쓰는 글자(쪽 번호, 표지 제목, 목차 줄 등)는 지움
결과: assets/design/{cover-a,cover-b,toc,beis-1..4}.svg
"""
import base64, io, pathlib, re, sys
from lxml import etree
from PIL import Image

NS = '{http://www.w3.org/2000/svg}'
XL = '{http://www.w3.org/1999/xlink}href'
OUT = pathlib.Path(__file__).resolve().parent.parent / 'assets' / 'design'

# (원본 번호, 저장 이름, 지울 글자 규칙)
TOC_ALL = object()
PAGES = [
    (1, 'cover-a', [r'^2026$', r'^부산 연구장비', r'^지역 연구기관이']),
    (2, 'cover-b', [r'^2026$', r'^부산 연구장비 카탈로그$', r'^지역 연구기관이']),
    (3, 'toc', TOC_ALL),
    (4, 'beis-1', 'HEADER'), (5, 'beis-2', 'HEADER'), (6, 'beis-3', 'HEADER'), (7, 'beis-4', 'HEADER'),
]


def text_of(el):
    return ''.join(el.itertext()).strip()


def process(src, name, rule):
    tree = etree.parse(str(src), etree.XMLParser(huge_tree=True, remove_blank_text=False))
    root = tree.getroot()
    style = root.find(f'.//{NS}style')
    # 1) 글자 지우기
    for t in list(root.iter(f'{NS}text')):
        s = text_of(t)
        tf = t.get('transform') or ''
        kill = False
        if rule is TOC_ALL:
            kill = True
        elif rule == 'HEADER':
            m = re.search(r'translate\(([-\d.]+)', tf)
            x = float(m.group(1)) if m else 0
            kill = s == '부산 연구장비 카탈로그' or (re.fullmatch(r'\d{2}', s) and x > 520)
        else:
            kill = any(re.search(p, s) for p in rule)
        if kill:
            t.getparent().remove(t)
    if rule is TOC_ALL and style is not None:
        # 목차 줄 구분선(옅은 선)은 편집기가 그림
        thin = [c for c, body in re.findall(r'\.(cls-\d+)\s*\{([^}]*)\}', style.text) if '#adc2e3' in body]
        for el in list(root.iter(f'{NS}path')):
            if set((el.get('class') or '').split()) & set(thin):
                el.getparent().remove(el)
    # 2) 큰 사진은 파일로
    k = 0
    PW, PH = 595.28, 841.89
    for im in root.iter(f'{NS}image'):
        href = im.get(XL) or im.get('href') or ''
        m = re.match(r'data:image/(png|jpe?g);base64,(.*)', href, re.S)
        if not m or len(href) < 60_000:
            continue
        raw = base64.b64decode(m.group(2))
        img = Image.open(io.BytesIO(raw))
        k += 1
        fn = f'{name}-{k}.jpg'
        # 쪽 전체 배경 사진(시안에서 쪽보다 조금 작게 놓인 것)은 쪽을 꽉 채우게 키움 → 오른쪽·아래 흰 틈 방지
        w, h = float(im.get('width', 0)), float(im.get('height', 0))
        tr = re.match(r'translate\(([-\d.]+)[ ,]+([-\d.]+)\)\s*scale\(([\d.]+)\)$', im.get('transform') or '')
        if tr and w and h and float(tr.group(3)) * w > 560:
            sc = max(PW / w, PH / h) * 1.002
            im.set('transform', f'translate({(PW - w * sc) / 2:.2f} {(PH - h * sc) / 2:.2f}) scale({sc:.5f})')
        if img.mode in ('RGBA', 'LA', 'P'):
            img = img.convert('RGBA')
            al = img.getchannel('A'); hist = al.histogram()
            if sum(hist[:250]) > al.width * al.height * 0.01:  # 투명한 부분이 1% 넘으면 PNG 유지
                fn = f'{name}-{k}.png'
                img.save(OUT / fn, optimize=True)
            else:
                img.convert('RGB').save(OUT / fn, quality=86, optimize=True)
        else:
            img.convert('RGB').save(OUT / fn, quality=86, optimize=True)
        im.set(XL, f'assets/design/{fn}')
    # 3) class·id 앞에 쪽 이름
    p = name.replace('-', '')
    for el in root.iter():
        if not isinstance(el.tag, str):
            continue
        if el.get('class'):
            el.set('class', ' '.join(f'{p}-{c}' for c in el.get('class').split()))
        if el.get('id'):
            el.set('id', f'{p}-{el.get("id")}')
        for a in list(el.attrib):
            v = el.get(a)
            if 'url(#' in v:
                el.set(a, v.replace('url(#', f'url(#{p}-'))
            if a in (XL, 'href') and v.startswith('#'):
                el.set(a, f'#{p}-{v[1:]}')
    if style is not None:
        css = re.sub(r'\.(cls-\d+)', lambda m: f'.{p}-{m.group(1)}', style.text)
        css = css.replace('url(#', f'url(#{p}-')
        style.text = css
    for a in ('id', 'data-name', 'width', 'height'):
        root.attrib.pop(a, None)
    root.set('class', 'dsvg')
    root.set('preserveAspectRatio', 'none')
    s = etree.tostring(root, encoding='unicode')
    (OUT / f'{name}.svg').write_text(s, encoding='utf-8')
    return len(s)


def main():
    src = pathlib.Path(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for n, name, rule in PAGES:
        f = next(src.glob(f'*_{n:02d}.svg'))
        print(name, f.name, f'{process(f, name, rule) // 1024} KB')


if __name__ == '__main__':
    main()

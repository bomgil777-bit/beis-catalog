"""BEIS 브랜드 팩 묶기.
- 전체 팩(참고 이미지 포함): 03_산출물/BEIS_브랜드팩.zip  (팀 내부 공유용, 깃허브에 올리지 않음)
- 글 팩(이미지 제외): design/brandpack/BEIS_브랜드팩_글.zip (생성기 페이지에서 내려받기)
"""
import zipfile, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
BP = ROOT / 'design' / 'brandpack'
OUT_FULL = ROOT.parent / '03_산출물' / 'BEIS_브랜드팩.zip'
TEXT = ['00_설정방법.md', '지침_붙여넣기.txt'] + [f'지식/{p.name}' for p in sorted((BP / '지식').glob('*.md'))]
IMGS = sorted((BP / '참고이미지').rglob('*.*'))

def skill_zip():
    import io
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(BP / 'claude-skill' / 'SKILL.md', 'beis-promo/SKILL.md')
        for t in TEXT[2:]:
            z.write(BP / t, 'beis-promo/references/' + pathlib.Path(t).name)
        for im in IMGS:
            z.write(im, 'beis-promo/assets/참고이미지/' + im.relative_to(BP / '참고이미지').as_posix())
        for lg in ['btp-logo.svg', 'btp-logo-white.svg']:
            z.write(ROOT / 'design' / 'assets' / lg, 'beis-promo/assets/' + lg)
    return buf.getvalue()

with zipfile.ZipFile(OUT_FULL, 'w', zipfile.ZIP_DEFLATED) as z:
    for t in TEXT: z.write(BP / t, 'BEIS_브랜드팩/' + t)
    for im in IMGS: z.write(im, 'BEIS_브랜드팩/참고이미지/' + im.relative_to(BP / '참고이미지').as_posix())
    for lg in ['btp-logo.svg', 'btp-logo-white.svg']: z.write(ROOT / 'design' / 'assets' / lg, 'BEIS_브랜드팩/로고/' + lg)
    z.writestr('BEIS_브랜드팩/claude-skill/beis-promo.zip', skill_zip())
with zipfile.ZipFile(BP / 'BEIS_브랜드팩_글.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    for t in TEXT: z.write(BP / t, 'BEIS_브랜드팩/' + t)
    z.write(BP / 'claude-skill' / 'SKILL.md', 'BEIS_브랜드팩/claude-skill/SKILL.md')
    z.writestr('BEIS_브랜드팩/참고이미지_안내.txt', '참고 이미지(스타일 시안·테리 설정표·포즈)는 내부 공유용이라 이 압축에 없습니다.\n담당자에게 드라이브로 공유받은 BEIS_브랜드팩.zip(전체 팩)을 쓰세요.\n')
print(OUT_FULL, OUT_FULL.stat().st_size)
print(BP / 'BEIS_브랜드팩_글.zip', (BP / 'BEIS_브랜드팩_글.zip').stat().st_size)

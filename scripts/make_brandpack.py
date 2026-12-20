"""BEIS 브랜드 팩 묶기.
- 전체 팩(참고 이미지 포함): BEIS_브랜드팩.zip + beis-promo.zip  (비공개 저장소 beis-outputs의 릴리스로 배포)
  환경변수 BRANDPACK_IMAGES = 참고이미지 폴더 (기본: design/brandpack/참고이미지, 공개 저장소에는 없음)
           BRANDPACK_OUT    = 결과 폴더 (기본: ../03_산출물)
- 글 팩(이미지 제외): design/brandpack/BEIS_브랜드팩_글.zip (생성기 페이지에서 내려받기)
"""
import zipfile, pathlib, sys, os
ROOT = pathlib.Path(__file__).resolve().parent.parent
BP = ROOT / 'design' / 'brandpack'
OUTDIR = pathlib.Path(os.environ.get('BRANDPACK_OUT') or ROOT.parent / '03_산출물'); OUTDIR.mkdir(parents=True, exist_ok=True)
IMGDIR = pathlib.Path(os.environ.get('BRANDPACK_IMAGES') or BP / '참고이미지')
OUT_FULL = OUTDIR / 'BEIS_브랜드팩.zip'
TEXT = ['00_설정방법.md', '지침_붙여넣기.txt'] + [f'지식/{p.name}' for p in sorted((BP / '지식').glob('*.md'))]
IMGS = sorted(IMGDIR.rglob('*.*'))
if not IMGS: sys.exit(f'참고 이미지가 없습니다: {IMGDIR}')

# Claude 스킬은 파일 이름을 영문으로 (업로드 호환)
REF_EN = {'01_브랜드가이드.md': '01_brand_guide.md', '02_사실자료.md': '02_facts.md', '03_테리캐릭터.md': '03_terry_character.md',
          '04_콘텐츠레시피.md': '04_content_recipes.md', '05_검수체크리스트.md': '05_review_checklist.md', '06_요청예시.md': '06_request_examples.md'}
IMG_EN = {'스타일A_베이지손그림': 'styleA_beige_handdrawn', '스타일A_표지': 'styleA_cover', '스타일B_블루3D테리': 'styleB_blue_3d_terry',
          '스타일C_단계형': 'styleC_steps', '스타일D_웹배너': 'styleD_web_banner', '스타일D_X배너': 'styleD_x_banner', '테리_설정표': 'terry_sheet'}
POSE_EN = ['phone_laptop', 'letter_approved', 'microscope', 'card_receipt', 'folder_docs', 'coin_cheer', 'goggles_beaker', 'wave_tablet']
def en_img(im):
    rel = im.relative_to(IMGDIR)
    if rel.parts[0] == '테리_포즈':
        k = int(im.stem.split('_')[1]); return f'terry_poses/terry_{k}_{POSE_EN[k-1]}{im.suffix}'
    return IMG_EN[im.stem] + im.suffix
def skill_zip():
    import io
    buf = io.BytesIO()
    md = (BP / 'claude-skill' / 'SKILL.md').read_text(encoding='utf-8')
    for a, b in REF_EN.items(): md = md.replace(a, b)
    md = md.replace('`assets/참고이미지/` — 스타일 시안 모음, `테리_설정표.png`, `테리_포즈/*.png`',
                    '`assets/refs/` — 스타일 시안 모음(styleA_beige_handdrawn·styleA_cover·styleB_blue_3d_terry·styleC_steps·styleD_web_banner·styleD_x_banner), `terry_sheet.png`(테리 설정표), `terry_poses/terry_N_*.png`(테리 포즈 1~8, 03 문서의 번호와 같음)')
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('beis-promo/SKILL.md', md)
        for t in TEXT[2:]:
            txt = (BP / t).read_text(encoding='utf-8')
            for a, b in IMG_EN.items(): txt = txt.replace(a + '.png', b + '.png').replace(a + '.jpg', b + '.jpg')
            txt = txt.replace('참고이미지/테리_포즈/', 'assets/refs/terry_poses/').replace('참고이미지/', 'assets/refs/')
            z.writestr('beis-promo/references/' + REF_EN[pathlib.Path(t).name], txt)
        for im in IMGS:
            z.write(im, 'beis-promo/assets/refs/' + en_img(im))
        for lg in ['btp-logo.svg', 'btp-logo-white.svg']:
            z.write(ROOT / 'design' / 'assets' / lg, 'beis-promo/assets/' + lg)
    return buf.getvalue()

with zipfile.ZipFile(OUT_FULL, 'w', zipfile.ZIP_DEFLATED) as z:
    for t in TEXT: z.write(BP / t, 'BEIS_브랜드팩/' + t)
    for im in IMGS: z.write(im, 'BEIS_브랜드팩/참고이미지/' + im.relative_to(IMGDIR).as_posix())
    for lg in ['btp-logo.svg', 'btp-logo-white.svg']: z.write(ROOT / 'design' / 'assets' / lg, 'BEIS_브랜드팩/로고/' + lg)
    z.writestr('BEIS_브랜드팩/claude-skill/beis-promo.zip', skill_zip())
with zipfile.ZipFile(BP / 'BEIS_브랜드팩_글.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    for t in TEXT: z.write(BP / t, 'BEIS_브랜드팩/' + t)
    z.write(BP / 'claude-skill' / 'SKILL.md', 'BEIS_브랜드팩/claude-skill/SKILL.md')
    z.writestr('BEIS_브랜드팩/참고이미지_안내.txt', '참고 이미지(스타일 시안·테리 설정표·포즈)는 내부 공유용이라 이 압축에 없습니다.\n비공개 저장소 beis-outputs의 릴리스에서 BEIS_브랜드팩.zip(전체 팩)을 받아 쓰세요(팀 권한 필요).\n')
(OUTDIR / 'beis-promo.zip').write_bytes(skill_zip())
print(OUT_FULL, OUT_FULL.stat().st_size)
print(BP / 'BEIS_브랜드팩_글.zip', (BP / 'BEIS_브랜드팩_글.zip').stat().st_size)

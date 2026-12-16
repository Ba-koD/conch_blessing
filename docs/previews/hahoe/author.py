"""하회탈 아홉 탈: 32x32 바닥 그림을 픽셀 단위로 직접 찍는다.

The masks follow one painted set of Hahoe replicas photographed from the front
(Indira Gandhi National Centre for the Arts, Man and Mask collection, nos. 139
and 145-152), the "restored" colours the user asked for on 2026-11-14 rather than
the faded national-treasure originals. Each photo was aligned to the 32x32 grid
and every cell's silhouette, through-holes, black/white/red paint and brightness
were read from it; the pixels were then placed by hand on that grid. The photos
are reference only and are not kept in the repository.

Every mask is a full 32-character row grid (the masks are not symmetric) with its
own palette; ' ' is transparent, and an outline in the mask's darkest tone is drawn
just outside the silhouette. Through-holes (an open mouth, 각시's braid loop)
stay transparent so the floor shows through. Run `python author.py preview
[outdir]` for the review sheets.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
SIZE = 32

MASKS = {}

# 양반 (IGNCA 139): 끝이 아래로 내려온 아치형 검은 눈썹과 그 안의 초승달 눈, 가운데서
# 만나는 눈썹 사이의 V, 둥근 큰 코와 양옆의 웃음 주름, 밝은 윗입술, 한 줄로 뚫린
# 입, 따로 단 턱 위의 짙은 주름, 관자놀이의 끈 매듭
MASKS['yangban'] = dict(
    pal={'K': (24, 13, 6), 'a': (72, 40, 8), 'b': (104, 62, 12), 'm': (136, 84, 20), 'l': (172, 120, 52), 'L': (212, 172, 110)},
    outline=(30, 16, 6),
    rows=[
        "                                ",
        "            aKKKKKKa            ",
        "          KallmmlmmmaK          ",
        "         allmmmmmmmmmba         ",
        "        llmmmmmaammmmmbb        ",
        "        lmKKKKmmmmKKKKmb        ",
        "       lmKKKKKKaaKKKKKKmb       ",
        "       lKKmllmKKKKmllmKKb       ",
        "      lKKmaKKamKKmaKKamKKb      ",
        "      lKmmKllKmaamKllKmmKb      ",
        "      KmllmllmmLammllmllmK      ",
        "     KKmlLlmllmLamllmlllmKK     ",
        "     KamllmallmLbmllamllmaK     ",
        "      mlLllmamlLlmmamlllmb      ",
        "      llllmaalLLllmaamllmb      ",
        "      lllmabmlLllmmmbamlmb      ",
        "      mlmmaKaKmmamKaKammmb      ",
        "       mmmabaaaaaaaabammb       ",
        "       lmamllLLLLLllmmamb       ",
        "       maba          abab       ",
        "       Kmaaa        aaamK       ",
        "        mammbbbbbbbbmmam        ",
        "        mmamllLLllmmmamb        ",
        "         mambaaaKaaabamb        ",
        "         mammbbaabbmmamb        ",
        "         lmmmmmllmmmmmmb        ",
        "          lmmmllLlmmmmb         ",
        "          lmmllLLlmmmmb         ",
        "           lmmlllmmmmb          ",
        "            lmmmmmmb            ",
        "             bmmmmb             ",
    ],
)

# 할미 (IGNCA 150): 위가 둥글고 아래로 뾰족한 달걀꼴, 머리 양옆의 작은 쪽, 이마 가운데
# 혹, 가운데가 V로 패인 짙은 눈썹과 그 위 밝은 능선, 흰 테두리 속 동그랗게 뚫린
# 눈, 번들거리는 광대, 둥근 코끝, 크게 뚫린 입, 뾰족한 턱으로 모이는 밝은 V선
MASKS['halmi'] = dict(
    pal={'K': (28, 17, 11), 'a': (52, 35, 25), 'b': (72, 51, 37), 'm': (96, 71, 53), 'l': (130, 103, 81), 'L': (192, 174, 146)},
    outline=(20, 16, 12),
    rows=[
        "                                ",
        "             bmmmmb             ",
        "           lmbbaabbml           ",
        "         almbbaaaabbmma         ",
        "        aKmmbaKKaabmmbK         ",
        "        KammaKbllaammbab        ",
        "        ammbaaallbbbmmmK        ",
        "        mmlllaabballlmmaa       ",
        "       bmbaKKKKllKKKKabma       ",
        "       lmbKlLlKbbKlLlKbma       ",
        "       lmbaLKLammaLKLabma       ",
        "      almbabllammabllabma       ",
        "      KmmbbababmmbababbmmK      ",
        "       lmmbbmbbmmbbmbbmma       ",
        "       lmmlLlbbmmbblLlmma       ",
        "       lmbmlmbammabmlmbma       ",
        "       lmbbmbamllmabmbbma       ",
        "       lmbbbbamLlmabbbbma       ",
        "       lmbbbbaKaaKabbbbma       ",
        "       lmbbbaaKKKKaabbbma       ",
        "       lmmbmllllllllmbmma       ",
        "        lmmba      abmma        ",
        "        lmba        abma        ",
        "         lmba      abmma        ",
        "         lmmllLLLllmmma         ",
        "         lmlmmmmmmmmlma         ",
        "          lmlmbbbbmlma          ",
        "           lmlmbbmlma           ",
        "            lmlmmlma            ",
        "             lmmmma             ",
        "              lmma              ",
    ],
)

# 초랭이 (IGNCA 149): 아래로 뾰족한 달걀꼴, 불룩 나온 밝은 앞짱구 이마와 이마의 붉은
# 결, 굵게 휜 눈썹, 짝짝이 눈(왼쪽이 낮다) 둘레의 그늘과 흰 테 속 구멍, 왼뺨의 X 칼집,
# 뭉툭한 주먹코, 이가 드러난 비뚤어진 입, 턱의 수염 구멍
MASKS['choraengi'] = dict(
    pal={'K': (24, 15, 11), 'a': (52, 33, 27), 'b': (76, 50, 40), 'm': (102, 70, 57), 'l': (134, 110, 98), 'L': (198, 188, 176), 'r': (96, 52, 36)},
    outline=(24, 16, 12),
    rows=[
        "                                ",
        "             mlllmmb            ",
        "           mlllmmmmmb           ",
        "          mlmmmmmmmmmb          ",
        "         mlmmrmmmmrmmmb         ",
        "        blmmrrmllmrrmmmb        ",
        "        mlmmrmlLllmrmmmb        ",
        "        mmrrmllLLlaKKammb       ",
        "       bmKKKKmlllmmKKKKab       ",
        "       mrKKKKKmlmmKKKKKKb       ",
        "      bmaKaaaabmmbalLlamab      ",
        "      KbKbalLlaabaaLKLambb      ",
        "      KmbmaLKLababalLlambbK     ",
        "      bmlmalLlababbaaabmmb      ",
        "      blmlmaaabmbabmlmlmb       ",
        "       lmLmlmbmllmaKamlmb       ",
        "       lLmlmbmlLLlabmlmmb       ",
        "       lmmlmbamllaaKabmmb       ",
        "       lmlmbaKKKaKabmmmmb       ",
        "        lmbalLlaLKLlabmb        ",
        "        lmbaKlaKKalabmmb        ",
        "        lmmbablLLlbmmmb         ",
        "         lmmmbmmmmmmmb          ",
        "         lmmmamammammb          ",
        "          lmmmmmmmmmb           ",
        "          lmmmmmmmmmb           ",
        "           lmmmrmmmb            ",
        "            lmmrmmb             ",
        "            lmmmmmb             ",
        "             lmmmb              ",
        "              lmb               ",
    ],
)

# 선비 (IGNCA 151): 위가 넓고 턱으로 좁아지는 얼굴, 털을 새긴 눈썹과 그 위 밝은 능선,
# 가운데 V로 찡그린 미간, 흰자에 검은 눈동자가 박힌 치켜 뜬 눈, 눈 아래 붉은 살집,
# 콧방울 넓은 붉은 코, 붉은 윗입술과 입꼬리 고리, 가늘게 뚫린 입, 따로 단 어두운 턱
MASKS['seonbi'] = dict(
    pal={'K': (22, 17, 14), 'a': (46, 36, 30), 'b': (66, 52, 42), 'm': (88, 70, 56), 'l': (118, 100, 84), 'L': (208, 200, 184), 'r': (96, 56, 42), 'R': (130, 82, 62)},
    outline=(16, 14, 11),
    rows=[
        "                                ",
        "            abbbbbba            ",
        "          abmmmmmmmmba          ",
        "        abmmmrmmmmrmmmba        ",
        "       abmmmrrmmmmrrmmmba       ",
        "       ablllllmbbmlllllba       ",
        "      abaKaKaKammaKaKaKaba      ",
        "      abaaKKKKaKKaKKKKaaba      ",
        "      abmrKKKKraarKKKKrmba      ",
        "     KabmKLLKLKrrKLKLLKmbaK     ",
        "     KabmrKKKKrrrrKKKKrmbaK     ",
        "      abmmrRRrmrrmrRRrmmbaK     ",
        "      abrRrmmrRrrRrmmrRrbaK     ",
        "      abbrrRRrbmmbrRRrrbba      ",
        "      abmbbabbmrrmbbabbmba      ",
        "      abmmbarRrRRrRrabmmba      ",
        "      abmmbrRrmRRmrRrbmmba      ",
        "       bmbarKKrrrrKKrabmb       ",
        "       bmbabaaaaaaaababmb       ",
        "       bmbKrRRRRRRRRrKbmb       ",
        "        baKaKKKKKKKKaKab        ",
        "        baKa       aaKab        ",
        "        baKmlllllllmmKab        ",
        "        baabmmmmmmmmbaab        ",
        "        abmmmmmmmmmmmmb         ",
        "         lmmmmmmmmmmmmb         ",
        "         lmmmmmmmmmmmmb         ",
        "          lmmmmmmmmmmb          ",
        "           lmmmmmmmmb           ",
        "            lmmmmmmb            ",
        "             bmmmmb             ",
    ],
)

# 백정 (IGNCA 152): 위가 넓은 얼굴, 가운데로 모이는 이마의 물결 주름과 미간 위 둥근 혹,
# 가운데 V로 찡그린 굵은 눈썹과 그 아래 가는 눈, 눈 아래 겹겹의 주름 능선, 넓은 콧방울,
# 밝은 윗입술과 입꼬리 고리, 어두운 입 틈, 뺨 양옆으로 늘어진 살, 따로 단 잿빛 턱
MASKS['baekjeong'] = dict(
    pal={'K': (24, 20, 16), 'a': (48, 38, 30), 'b': (66, 54, 42), 'm': (92, 76, 58), 'l': (128, 108, 84), 'L': (178, 160, 132), 'g': (72, 66, 58), 'G': (108, 100, 90), 'd': (42, 38, 33)},
    outline=(18, 16, 13),
    rows=[
        "                                ",
        "           bmmmmmb              ",
        "         bmmlllllmmmb           ",
        "        bmmlllmmmlllmmb         ",
        "        bmlaaalllaaalmmb        ",
        "        blallLaaaLllalmb        ",
        "       bmalaaalLLlaaalamb       ",
        "       bmlaKKKaLLaKKKalmb       ",
        "       bmaKKKKKaaKKKKKamb       ",
        "       bmKalllaKKalllaKmb       ",
        "       bmaaKKKaaaaKKKaamb       ",
        "      ammlalLlaaaalLlalmma      ",
        "       mlalaaammmmaaalalb       ",
        "       malLllamllmallLlab       ",
        "       laaaalmmllmmlaaaab       ",
        "       llLlamlmLLmlmalLlb       ",
        "       lmaaalalLLlalaaamb       ",
        "       lmmalmKallaKmlammb       ",
        "       lmmalaaaaaaaalammb       ",
        "       aKmalLLLLLLLLlamKa       ",
        "        almKKKKKKKKKKmla        ",
        "        lmdGGGGGGGGGGdma        ",
        "        lldggGgggggggdlm        ",
        "         ldgGggggggggdm         ",
        "          dgGGgggggggd          ",
        "          dgGggggggggd          ",
        "          dgGggggggggd          ",
        "           dGgggggggd           ",
        "           dgGggggggg           ",
        "            dggggggd            ",
        "              dggd              ",
    ],
)

# 부네 (IGNCA 145): 정수리 양 모서리가 솟은 검은 머리쓰개와 그 안쪽 은회색 띠, 이마 위가
# 그을린 분 바른 크림빛 얼굴, 이마 가운데 분홍 곤지, 가는 반달 눈썹, 웃는 실눈, 길고
# 곧은 콧날, 둥근 연지, 콧방울에서 양쪽으로 흐르는 팔자 능선, 작게 벌린 붉은 입
MASKS['bune'] = dict(
    pal={'K': (22, 20, 26), 'g': (118, 122, 138), 'G': (176, 180, 190), 'L': (230, 212, 172), 'l': (202, 176, 130), 'm': (170, 138, 94), 'b': (134, 100, 62), 'a': (98, 68, 42), 'P': (222, 150, 150), 'R': (176, 64, 56)},
    outline=(20, 18, 22),
    rows=[
        "                                ",
        "            KKKKKKKK            ",
        "         KKgGGGGGGGGggKK        ",
        "         KgKKKKKKKKKKKgK        ",
        "        KgKKmmbbbbmmKKKgK       ",
        "        KgKamllllllmaKgK        ",
        "        KgamllllllllmagK        ",
        "       KgamllLLllLLllmagK       ",
        "       KgmlLLLLPPLLLLlmgK       ",
        "      KKglLLLLLPPLLLLLlgKK      ",
        "      KKglLLLLLLLLLLLLlgKK      ",
        "      KKgLLbbbLLLLbbbLLgKK      ",
        "      KKgLbLLLbllbLLLbLgKK      ",
        "     KKKgLaLLLammaLLLaLgKKK     ",
        "     KKKgLLaaaLmmLaaaLLgKKK     ",
        "     KKKgLLLLLlmmlLLLLLgKKK     ",
        "      KKgLLLLLlmmlLLLLLgKK      ",
        "      KKgLLLLLmllmLLLLLgKK      ",
        "      KKgLLPPLmllmLPPLLgKK      ",
        "      KKgLPPPLmllmLPPPLgKK      ",
        "      KKgLLPLmbmmbmLPLLgKK      ",
        "      KKgLLLbbLLLLbbLLLgKK      ",
        "      KgbbbbLLRKKRLLbbbbgK      ",
        "        bLLLLLLRRLLLLLLb        ",
        "        mLLLLLLLLLLLLLLm        ",
        "         mLLLLLLLLLLLLm         ",
        "          mLLLLLLLLLLm          ",
        "           mLLLLLLLLm           ",
        "           mlLLLLLLlm           ",
        "            mlLLLLlm            ",
        "              mllm              ",
    ],
)

# 중 (IGNCA 147): 위가 넓은 붉은 옻칠 얼굴, 정수리 아래 붉게 빛나는 혹, W로 물결치는
# 붉은 눈썹 능선, 붉은 눈두덩 아래 가늘게 뜬 초승달 눈, 두 덩이로 불룩한 들린 코,
# 박장대소하듯 크게 뚫린 입과 은회색 입꼬리 살, 따로 단 검고 번들거리는 턱
MASKS['jung'] = dict(
    pal={'K': (22, 11, 9), 'a': (44, 22, 16), 'b': (62, 32, 24), 'm': (84, 44, 32), 'r': (128, 56, 38), 'R': (182, 98, 72), 'g': (58, 56, 52), 'G': (104, 102, 96), 's': (140, 140, 132), 'y': (118, 108, 60)},
    outline=(20, 10, 8),
    rows=[
        "                                ",
        "            bmmmmmmb            ",
        "         bmmbbbbbbbmmb          ",
        "        bmbbbbbmmbbbbmb         ",
        "       bmbaabbmRRmbbaamb        ",
        "       bmarRRrarrarRRramb       ",
        "      bmarKKKKraarKKKKramb      ",
        "      bmrKKaaKKrrKKaaKKrmb      ",
        "      bmKarRRrKaaKrRRraKmb      ",
        "      bmaryyKyrKKryKyyramb      ",
        "      bmaKKKKKarraKKKKKamb      ",
        "     KbmrarrrabrrbarrrarmbK     ",
        "     KbmabamrrmbbmrrmabambK     ",
        "     abmaamrRrmbbmrRrmaamba     ",
        "      mraamrRRrmmrRRrmaarm      ",
        "      mrabamrrmbbmrrmabarm      ",
        "      mraababaaaaabaabaarm      ",
        "      mssaKKKKKKKKKKKKassm      ",
        "       sssaKK      KKasss       ",
        "       msa            asm       ",
        "       rma            amr       ",
        "        rmgGGGGGGGGGGgmr        ",
        "        rmKggggggggggKmr        ",
        "        rKggGGGGggggggKr        ",
        "         KggGGGgggggggK         ",
        "          KgGGgggggggK          ",
        "          KgGggggggggK          ",
        "          KggggggggggK          ",
        "           KggGGGgggK           ",
        "            KggggggK            ",
        "              KggK              ",
    ],
)

# 각시 (IGNCA 148): 둥근 덩이가 줄지은 넓은 머리 장식과 붉은 테, 얼굴을 감싸 내려오는
# 잿빛 머리틀, 크림빛 갸름한 얼굴, 가는 눈썹과 아래로 깐 실눈, 긴 콧날, 옅은 연지,
# 인중의 가는 금, 꼭 다문 분홍 입술, 왼쪽은 가늘고 오른쪽은 끝이 고리진 머리채
MASKS['gaksi'] = dict(
    pal={'K': (52, 26, 18), 'r': (104, 50, 38), 'g': (92, 90, 84), 'G': (130, 128, 120), 'd': (62, 60, 56), 'C': (222, 208, 172), 'c': (194, 178, 142), 'm': (168, 150, 114), 'p': (214, 160, 150), 'l': (196, 122, 112), 's': (120, 116, 108), 'e': (92, 82, 72)},
    outline=(52, 24, 18),
    rows=[
        "                                ",
        "       rrr  rrr rrrr  r         ",
        " rrgGgrgGgrgGGgrrgGgrgGgrggr    ",
        " rgGGgggGGgggGGgggGGgggGGgGgr   ",
        " rgGggggggggggggggggggggggggr   ",
        " rgggrrrrrrrrrrrrrrrrrrrrrgr    ",
        "  rggrgGgdddddddddddddgGgr      ",
        "    rrgGgddcCCCCCCCCcddgGgr     ",
        "     rgGgdcCCCCCCCCCCcdgGgr     ",
        "     rgGgdcCCCCCCCCCCcdgGgr     ",
        "     rgGgdcCCCCCCCCCCcdgGgr     ",
        "     rgGgdcCCCCCCCCCCcdgGgr     ",
        "     rgGgdcCCCCCCCCCCcdgGgr     ",
        "     rgGgdcCsssCCsssCcdgGgr     ",
        "    KrgGgdcCCCCccCCCCcdgGgrK    ",
        "     rgGgdceeeecceeeecdgGgrK    ",
        "     rgGgdcCCCcCCcCCCcdgGgr     ",
        "     rgGgdcCCCcCCcCCCcdgGgr     ",
        "     rgGgdcCpCcCCcCpCcdgGgr     ",
        "     rgGgdcCpCcCCcCpCcdgGgr     ",
        "      rggdcCpCcCCcCpCcdgGgr     ",
        "      rggdcCCcmccmcCCcdgGgr     ",
        "      rggdCCCCmssmCCCdgGggr     ",
        "      rgr cCCCCssCCCc rgGgr     ",
        "       gr cCCllsslCCc rgGgr     ",
        "       gr cCCClllCCc  rg gr     ",
        "       gr  cCCCCCCCc rgg gr     ",
        "       gr   cCCCCCc  rgg gr     ",
        "       rr     ccc    rggggr     ",
        "                      rgggr     ",
        "                      rrrr      ",
    ],
)

# 이매 (IGNCA 146): 아주 넓은 주황빛 얼굴과 정수리에서 양옆으로 흘러내리는 검은 머리선,
# 가운데 V로 이어진 아치 눈썹과 그 안의 겹진 눈두덩·처진 눈, 크게 처진 볼살의 사선 주름,
# 끝이 잘려 나간 코, 가운데가 갈라진 윗입술, 턱 없이 양옆으로 늘어진 두 볼 자락
MASKS['imae'] = dict(
    pal={'K': (26, 18, 10), 'a': (112, 58, 16), 'b': (150, 82, 26), 'm': (186, 106, 38), 'l': (214, 136, 58), 'L': (238, 176, 98)},
    outline=(40, 20, 6),
    rows=[
        "                                ",
        "            aKKKKKKa            ",
        "         KKKbmmmmmmbKK          ",
        "        KKbmlllllllmmbKK        ",
        "      KKbmllllllllllllmbKK      ",
        "      KbmllllllllllllllmbK      ",
        "     KKbmlKKKlLLLLlKKKlmbKK     ",
        "     KbmKKKKKKlLLlKKKKKKmbK     ",
        "    KKbKKllllKKllKKllllKKbKK    ",
        "    KbmKlLLlmKKaaKKmlLLlKmbK    ",
        "    KbmKaKKKalaKKalaKKKaKmbK    ",
        "    bmKallllmlallalmllllaKmb    ",
        "   bmmKmLLlllmallamlllLLmKmmb   ",
        "   bmKalLLLlmmlLLlmmlLLLlaKmb   ",
        "   bmKmllllbamlLLlmabllllmKmb   ",
        "   bKmllllblamlLLlmalbllllmKb   ",
        "   bmllllbllamlLLlmallbllllmb   ",
        "  KKmlllblllamlLLlmalllblllmKK  ",
        "  KKmllblllmamlLLlmamlllbllmKK  ",
        "  KmllblllmmamlLLlmammlllbllmK  ",
        "   bmlllllmmbaKLLKabmmlllllmb   ",
        "    bmlllmaaaaaKKaaaaamlllmb    ",
        "    bmllmlLLllm  mllLLlmllmb    ",
        "    bmlllmmaaaa  aaaammlllmb    ",
        "    bmlLllm          mllLlmb    ",
        "     mlLllm          mllLlm     ",
        "     bmlLlm          mlLlmb     ",
        "      bmlla          allmb      ",
        "      bmlla          allmb      ",
        "       bmla          almb       ",
        "       bbbb          bbbb       ",
    ],
)


ORDER = ['yangban', 'halmi', 'choraengi', 'seonbi', 'baekjeong', 'bune', 'jung', 'gaksi', 'imae']

INFO = {
    'yangban': ('양반탈', '보물방', '거드름 피우는 양반, 턱이 따로 움직여 크게 웃는다',
                ['거드름: 쏘지 않고 가만히 서 있는 동안', '웃어넘기기 확률 2배']),
    'halmi': ('할미탈', '상점', '영감이 사 온 청어를 혼자 다 먹는 할미',
              ['혼자 다 먹기: 방의 픽업이 나에게 끌려오고,', '상점 물건 10% 할인']),
    'choraengi': ('초랭이탈', '비밀방', '양반의 하인, 재빠르고 경망스러워 양반을 놀린다',
                  ['이동 속도 +0.3,', '놀림 혼란 시간 2배']),
    'seonbi': ('선비탈', '도서관', '사서삼경을 다 읽었다고 뽐내는 선비',
               ['방을 깰 때 액티브 충전 한 칸 더,', '행운 +1']),
    'baekjeong': ('백정탈', '희생방', '소를 잡아 염통과 소불알을 파는 백정',
                  ['공격력 +1, 적을 죽이면 5% 확률로', '염통(빨간 하트 반 칸)']),
    'bune': ('부네탈', '아케이드', '중을 홀린 요염한 부네',
             ['내 눈물에 맞은 적 10% 확률로', '홀림(아군, 5초)']),
    'jung': ('중탈', '악마방', '부네에게 반해 계를 깬 파계승',
             ['악마방 거래 값이 하트 한 칸 싸짐', '(최소 한 칸)']),
    'gaksi': ('각시탈', '천사방', '마을 신(서낭각시), 무동을 타고 마을에 든다',
              ['층에 들어설 때 소울 하트 한 칸,', '웃어넘기기 +15%p']),
    'imae': ('이매탈', '저주방', '턱이 없어 늘 웃는 선비의 하인',
             ['웃어넘기기 +20%p, 대신 맞으면', '웃음이 터져 0.5초 멈칫']),
}

# What each drawing shows, read from the replica photo (the official notes of the
# Preservation Society, hahoemask.co.kr, agree on the defining traits).
NOTES = {
    'yangban': '끝이 내려온 아치 눈썹 속 초승달 눈, 둥근 큰 코와 웃음 주름, 한 줄로 뚫린 입, 따로 단 턱',
    'halmi': '아래로 뾰족한 달걀꼴, 머리 양옆의 쪽, V로 패인 눈썹, 흰 테 속 동그랗게 뚫린 눈, 크게 뚫린 입',
    'choraengi': '불룩 나온 앞짱구 이마, 짝짝이 눈, 왼뺨의 X 칼집, 주먹코, 이가 드러난 비뚤어진 입, 뾰족한 턱',
    'seonbi': '털을 새긴 눈썹, 흰자에 박힌 눈동자, 눈 아래 붉은 살집, 넓은 콧방울, 입꼬리 고리, 따로 단 턱',
    'baekjeong': '이마의 물결 주름과 혹, 가운데 V로 찡그린 눈썹, 겹겹의 주름 능선, 늘어진 뺨, 따로 단 잿빛 턱',
    'bune': '검은 머리쓰개와 은회색 띠, 크림빛 얼굴, 분홍 곤지와 연지, 웃는 실눈, 긴 콧날, 팔자 능선, 작은 붉은 입',
    'jung': '붉은 옻칠 얼굴과 혹, W로 물결치는 눈썹 능선, 두 덩이 코, 크게 뚫린 입과 은회색 입꼬리, 검은 턱',
    'gaksi': '둥근 덩이가 줄지은 머리 장식, 잿빛 머리틀, 아래로 깐 실눈, 긴 콧날, 다문 입술, 끝이 고리진 머리채',
    'imae': '턱이 없다. 정수리에서 흘러내리는 검은 머리선, V로 이어진 눈썹, 처진 볼살, 잘려 나간 코끝, 갈라진 윗입술',
}


def image(key):
    spec = MASKS[key]
    rows = spec['rows']
    filled = lambda x, y: 0 <= y < len(rows) and 0 <= x < SIZE and rows[y][x] != ' '
    im = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    px = im.load()
    for y in range(SIZE):
        for x in range(SIZE):
            if filled(x, y):
                px[x, y] = spec['pal'][rows[y][x]] + (255,)
            elif any(filled(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = spec['outline'] + (255,)
    return im


def big(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def font(size, bold=False):
    return ImageFont.truetype('C:/Windows/Fonts/malgunbd.ttf' if bold else 'C:/Windows/Fonts/malgun.ttf', size)


def floor_tile(w, h):
    path = os.path.join(ROOT, '..', '..', 'extracted_resources', 'resources', 'gfx', 'backdrop', '01_basement_nfloor.png')
    try:
        src = Image.open(path).convert('RGBA')
        tile = Image.new('RGBA', (w, h), (70, 56, 48, 255))
        for yy in range(0, h, src.height):
            for xx in range(0, w, src.width):
                tile.alpha_composite(src, (xx, yy))
        return tile
    except OSError:
        return Image.new('RGBA', (w, h), (70, 56, 48, 255))


def sheet(out):
    ims = {k: image(k) for k in ORDER}
    cw, ch = 640, 360
    head = 120
    foot = 150
    W, H = cw * 3, head + ch * 3 + foot
    s = Image.new('RGBA', (W, H), (24, 22, 26, 255))
    d = ImageDraw.Draw(s)
    d.text((24, 20), '하회탈 아홉 탈 (32x32 바닥 그림, 채색 복원 탈 기준)', font=font(34, True), fill=(240, 232, 214))
    d.text((24, 70), '방마다 정해진 탈이 하나씩 놓이고, 닿으면 그 탈로 바꿔 씁니다. 쓰던 탈은 그 자리에 벗어 둡니다.',
           font=font(19), fill=(190, 182, 170))
    floor = floor_tile(256, 256)
    for i, k in enumerate(ORDER):
        x, y = (i % 3) * cw, head + (i // 3) * ch
        d.rounded_rectangle((x + 10, y + 8, x + cw - 10, y + ch - 8), 14, fill=(36, 33, 38, 255), outline=(70, 64, 72, 255))
        bg = floor.copy()
        shadow = Image.new('RGBA', (256, 256), (0, 0, 0, 0))
        ImageDraw.Draw(shadow).ellipse((40, 214, 216, 246), fill=(0, 0, 0, 90))
        bg.alpha_composite(shadow)
        bg.alpha_composite(big(ims[k], 8))
        s.alpha_composite(bg, (x + 24, y + 26))
        s.alpha_composite(big(ims[k], 1), (x + 290, y + 30))
        s.alpha_composite(big(ims[k], 2), (x + 330, y + 22))
        name, room, who, eff = INFO[k]
        d.text((x + 404, y + 22), name, font=font(30, True), fill=(250, 240, 220))
        d.text((x + 292, y + 96), room + '에 놓임', font=font(20, True), fill=(236, 186, 92))
        tx, ty = x + 292, y + 132
        for line in wrap(who, 15):
            d.text((tx, ty), line, font=font(16), fill=(170, 164, 156)); ty += 22
        ty += 10
        for line in eff:
            d.text((tx, ty), line, font=font(18, True), fill=(226, 236, 246)); ty += 26
        ty = y + 292
        d.text((x + 24, ty), '생김새', font=font(14, True), fill=(150, 170, 196))
        for line in wrap(NOTES[k], 36):
            d.text((x + 76, ty), line, font=font(14), fill=(150, 160, 176)); ty += 20
    by = head + ch * 3 + 12
    d.text((24, by), '바탕 효과 (어느 탈을 쓰든)', font=font(22, True), fill=(240, 232, 214))
    d.text((24, by + 40), '웃어넘기기: 맞을 때 25% 확률로 피해를 받지 않음 (행운 1당 +2.5%p, 최대 60%)', font=font(19), fill=(210, 204, 196))
    d.text((24, by + 72), '놀림: 나를 때린 적이 3초 혼란 (보스는 1초)', font=font(19), fill=(210, 204, 196))
    d.text((24, by + 104), '탈을 처음 쓰기 전에는 맨 하회탈(바탕 효과만). 쓴 탈은 층을 넘어가도 그대로이고 플레이어마다 따로입니다.',
           font=font(17), fill=(160, 154, 146))
    s.save(out)


def wrap(text, n):
    words, lines, cur = text.split(' '), [], ''
    for w in words:
        if cur and len(cur) + 1 + len(w) > n:
            lines.append(cur); cur = w
        else:
            cur = (cur + ' ' + w) if cur else w
    if cur:
        lines.append(cur)
    return lines


def strip(out, scale):
    ims = [image(k) for k in ORDER]
    pad = 4
    s = Image.new('RGBA', ((SIZE + pad) * len(ims) * scale, (SIZE + pad * 2) * scale), (54, 46, 42, 255))
    for i, im in enumerate(ims):
        s.alpha_composite(big(im, scale), ((SIZE + pad) * i * scale + pad * scale // 2, pad * scale))
    s.save(out)


def scene(out):
    """Every mask lying on a basement floor at gameplay scale (x3 for the screen)."""
    floor = floor_tile(52 * 9 + 40, 120)
    for i, k in enumerate(ORDER):
        x = 20 + i * 52 + 10
        sh = Image.new('RGBA', floor.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).ellipse((x + 4, 72, x + 28, 80), fill=(0, 0, 0, 80))
        floor.alpha_composite(sh)
        floor.alpha_composite(image(k), (x, 46))
    big(floor, 3).save(out)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'preview'
    outdir = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, '.tmp', 'hahoe')
    os.makedirs(outdir, exist_ok=True)
    if cmd == 'preview':
        for k in ORDER:
            for y, row in enumerate(MASKS[k]['rows']):
                if len(row) != SIZE or any(c != ' ' and c not in MASKS[k]['pal'] for c in row):
                    raise SystemExit('%s row %d is malformed' % (k, y))
        sheet(os.path.join(outdir, 'hahoe_masks_sheet.png'))
        strip(os.path.join(outdir, 'hahoe_masks_1x.png'), 1)
        strip(os.path.join(outdir, 'hahoe_masks_x8.png'), 8)
        scene(os.path.join(outdir, 'hahoe_masks_floor.png'))
        for k in ORDER:
            image(k).save(os.path.join(outdir, 'mask_%s.png' % k))
        print('wrote', outdir)
    else:
        raise SystemExit('usage: author.py preview [outdir]')


if __name__ == '__main__':
    main()

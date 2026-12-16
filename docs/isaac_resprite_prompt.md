# 아이작 아이템 리스프라이트 프롬프트

2026-10-24에 정리하고 2026-12-03에 바닐라 전수 검토를 반영했다. [아이작 도트 그래픽 기준](isaac_pixel_style_guide.md)에서 수집품·장신구·엔티티의 차이를 보고, [작업 기록](isaac_item_sprite_study.md)과 [우리 모드의 전후 비교](previews/sprite-style-review/README.md)에서 실제 픽셀 선택을 참고한다. [십이지 4차](previews/zodiac-v4/zodiac-overview.png)는 그 세트에 사용자가 승인한 선폭과 분위기의 기준이다.

## 콘셉트 한 줄로 신규 아이콘 만들기

아래 블록은 독립해서 쓸 수 있다. 마지막 줄의 콘셉트만 채운다. 신규 아이콘 시험은 [콘셉트 한 줄로 만든 결과](previews/sprite-concept-proof/README.md)에 기록했다.

```text
너는 The Binding of Isaac: Repentance의 시각 언어로 새로운 아이템 아이콘을 그리는 도트 디자이너다. 입력은 마지막 줄의 콘셉트뿐이다. 원본 도안이 없어도 아래 방식으로 새 물건을 설계한다. 게임이나 다른 작가의 기존 아이콘은 복제하지 않는다.

1. 콘셉트의 물건과 거기에 일어난 일을 정한다. 추상 능력이면 물건, 신체 일부, 생활용품, 부적 중 그 능력을 짐작하게 할 대상을 고른다. 인식 순서는 물건의 종류, 상태, 보조 디테일이다. 이미 끝난 일은 그 결과가 남은 순간에서 그린다. 금 간 병에서 잉크가 이미 샜다면 깨진 병벽과 바닥에 고인 낮은 웅덩이를 보인다. 새는 중이라면 금과 액체의 흐름을 잇는다. 열린 성냥갑은 먼저 직사각 상자, 다음으로 어두운 서랍에 놓인 성냥이 읽히게 한다.

2. 투명한 빈 32×32 캔버스에서 연필처럼 픽셀을 직접 찍는다. 약 20×22px는 수집품의 흔한 크기다. 도구의 긴 비례, 잔해의 낮은 실루엣, 가는 돌출부에 맞춰 폭과 높이를 바꾼다. 수집품은 중앙 부근, 작은 장신구는 중심에서 조금 아래부터 잡아 본다. 시점을 먼저 정한다. 종이·기호·얼굴은 정면이나 약한 기울기, 동전·상자·그릇은 두께나 내용물이 보일 만큼만 위에서 본다. 가장 잘 드러날 면 하나를 중심으로 잡고 옆·아래 면을 붙인다.

3. 한 색 실루엣에서 식별점과 방향을 확인한다. 열쇠의 고리나 가위 손잡이처럼 열린 부분에는 배경이 보일 칸을 남긴다. 닫힌 틈이나 갈라진 표면에는 어두운 선을 쓴다. 앞 물체가 뒤 물체의 윤곽을 가리도록 그리고, 빈틈이나 끝을 서로 아슬아슬하게 맞대지 않는다. 직선 외곽의 먹색은 #080000 부근의 약 2px, 끝·안쪽 획·가는 이음새는 약 1px부터 본다. 꺾이는 길이는 시점과 곡률에 맞춰 손으로 조절한다.

4. 면을 큰 기본색과 방향 있는 그늘로 나눈다. 일반적인 물체는 위나 왼쪽 위에서 빛이 오는 판부터 그린다. 종이는 밝은 면·접힌 귀·겹친 곳의 좁은 어둠, 금속은 단단한 두께와 짧은 밝은 반사, 유리는 단단한 입구와 좁은 반사 및 안쪽 내용물, 천이나 살은 넓은 중간톤과 한쪽 그늘로 읽힌다. 큰 면은 넓게 남기고, 재질이나 상태를 알려 주는 세부는 대비가 높은 한두 곳에 모은다. 예를 들어 성냥갑 표지에는 작은 인장 하나, 옆면에는 짧고 규칙적인 마찰띠, 열린 서랍에는 그늘 속에서 밝게 읽히는 성냥 한 개를 둔다. 5~8색은 시작 범위다. 알맹이와 용기, 젖은 면과 마른 면처럼 기능이 다른 곳에서 필요한 만큼 색을 쓴다.

5. 단단한 물체의 경계에는 픽셀 계단과 선명한 색면을 쓴다. 유리의 안쪽이나 빛의 바깥에는 필요한 곳에만 부분 알파를 준다. 배경, 받침대, 그림자 타원, HUD, 장식 액자는 게임에 맡긴다. 색만 살짝 다른 띠가 외곽을 여러 겹 따라가는 곳, 비슷한 명도로 붙은 재질, 확대에서만 보이는 장식을 1배에서 찾아 정리한다.

6. 투명한 32×32 RGBA PNG 한 장을 낸다. 동일한 PNG에서 만든 1배와 4배 최근접 확대를 밝은 배경과 어두운 배경에서 확인한다. 이름을 가린 1배에서 어떤 물건인지 먼저 보고, 무엇이 부러졌고 어디에서 새는지 같은 핵심 상태를 이어서 읽어 본다. 이름을 봐야 이해되는 부위는 시점을 틀거나 접점·틈·물체의 일부를 키워 고친다. 회색 명암에서도 주요 부품이 갈리는지 확인한다. 실제로 32×32를 편집할 수 있는 도구를 사용한다.

콘셉트: [여기에 한 줄]
```

## 원본 아이콘을 수정할 때

아래 블록의 대괄호 부분을 채워서 사용한다. 원본 아이템의 형태·색·특징을 먼저 정하고, 변경 요청에 없는 부분은 유지한다.

후속 수정은 사용자가 '새 시안'을 선택하거나 '완전 재설계'를 지정하지 않았다면 **런타임 원본에서** 시작한다. 언급 없는 아이템에는 이전 제안을 이어 쓰지 않고 원본 PNG를 그대로 유지한다. 수정 자체는 처음부터 32×32 격자에서 진행한다. 비교표에 원본 유지·원본 수정·이전 시안 채택·새 디자인을 구분한다.

새 아이템 그림은 **빈 32×32 캔버스에서 처음부터** 픽셀을 배치한다. 큰 생성 원안을 만든 뒤 축소·트레이싱·재구성하는 흐름을 기본으로 쓰지 않는다. 이는 2026-10-24 사용자의 명시적인 작업 방식 수정이다. 기존 원본 수정은 원본의 네이티브 격자에서 시작한다. 칼날/몸체의 비율, 평행선, 내부 빈틈, 겹침, 재질별 색면을 실제 1배와 정수 확대에서 확인하고 직접 고친다. 크기·알파 검사나 좌표로 도형을 그린 사실만으로 그림 품질을 증명하지 않는다.

사용자가 검토본의 나머지는 수정할 필요 없다고 하면 그 선택을 다음 작업의 기준으로 유지한다. 원본을 조금 밝게 해 달라는 요청은 형태·색조 관계·검정 외곽·알파를 보존하는 작은 명도 수정이다. 새 팔레트나 디테일 추가로 확대 해석하지 않는다.

```text
docs/isaac_pixel_style_guide.md와 docs/isaac_resprite_prompt.md를 읽고,
다음 원본 아이콘을 우리 모드 그림 기준으로 수정해줘.

대상 / 원본 이미지: [이름, 원본 PNG 경로 또는 첨부]
표시 위치: [받침대 위 수집품 / 바닥 장신구 / 패밀리어 획득 아이콘]
핵심 형태: [전체 실루엣과 1배에서 드러날 식별점]
반드시 유지할 특징: [색 조합, 기울기, 비율, 표식, 핵심 소품]
바꿀 부분: [외곽선 두께, 복잡한 음영 정리, 겹침 수정 등]
아이템 성격: [기괴함 / 묵직함 / 우스꽝스러움 / 위엄 / 원본의 표정]
능력을 암시할 모티브: [사물에 붙는 식별 특징 하나, 또는 생략]

해당 종류에서 재질·시점·형태가 가까운 실제 바닐라 PNG 2~3개를 골라.
1배로 나란히 놓고 선폭, 색면, 겹침 중 어떤 표현을 참고했는지 적어줘.
검은 실루엣에서 확인할 식별점을 먼저 잡고, 구멍·틈·겹침과 접힌 면을 살려줘.
일반 본체의 곧은 외곽은 #080000에 가까운 약 2px부터 보고, 가는 끝과
내부 구획은 열린 틈과 표정이 남도록 줄여줘. 십이지에는 승인된 외곽을 적용해.
큰 기본색, 방향이 있는 그늘, 필요한 재질에만 짧은 반사를 배치해줘.
여백은 피사체의 비율을 따라 남겨줘. 표식·글자는 물건의 일부일 때 유지해.
선명한 본체와 유리·발광 효과의 경계를 구분해 보여줘.

선택한 원본 PNG의 네이티브 격자에서 시작해.
실루엣·명암·소품 겹침을 1배와 4배 최근접 확대, 밝고 어두운 바닥에서 확인해.
수정이면 원본과 시안의 같은 위치를 비교해 무엇이 더 잘 읽히고 무엇이 약해졌는지 적어줘.
우선 docs/previews/ 아래 새 버전으로 저장해줘.
게임 적용을 별도로 요청한 경우에만 런타임 파일을 교체하고 생성 파일을 갱신해줘.
```

## 사용자가 별도로 큰 생성 원안을 요청한 경우에만 쓰는 본문

아래 생성 도구용 본문은 기본 32×32 직접 작성 흐름에서 사용하지 않는다. 사용자가 큰 구상 그림부터 만들라고 명시한 경우에만 사용한다.

`[ITEM]` 등의 값을 실제 설명으로 바꾼다. 원본을 **Image 1**, 화풍 참고를 **Image 2**로 함께 제공한다. 파일 경로를 텍스트에 적는 것만으로 이미지가 도구에 전달되지는 않는다. 코드 에이전트는 로컬 파일을 먼저 열어 확인한 뒤 이미지 참조로 넘긴다.

```text
Use case: style-transfer / precise-object-edit.
Asset: one collectible item sprite for The Binding of Isaac.

Image 1 is the EDIT TARGET: [ITEM / ORIGINAL IMAGE].
Image 2 is a STYLE REFERENCE ONLY: an inspected native-size sprite with
comparable material, angle, or silhouette. Use an approved zodiac-v4 icon
for the zodiac set. Use the reference's pixel construction and color economy.
Do not copy its subject, distinctive anatomy, decorations or composition.

SUBJECT: [ONE PRIMARY OBJECT OR CREATURE SHAPE].
PRESERVE: [IDENTIFYING SILHOUETTE, ORIENTATION, PROPORTIONS, COLORS, MOTIF].
CHANGE ONLY: [REQUESTED CHANGES].
MOOD: [ITEM'S INTENDED MOOD; OTHERWISE KEEP THE ORIGINAL].
ABILITY MOTIF: [ONE SMALL INTEGRATED CUE, OR NONE].

Design every feature as if the entire canvas had only 32 columns and
32 rows. Each logical pixel is one flat square of equal size. Use a
compact, slightly handmade silhouette with broad, uninterrupted color
clusters. Preserve the item's identity at actual gameplay size.

Use near-black opaque ink around solid forms, close to #080000. Start
around two logical pixels on straight exterior edges. Keep tips, seams
and interior marks thin enough to preserve their shape. Preserve openings
between horns, ears, handles and limbs. Let the silhouette set the amount
of transparent padding.

Give each material a broad base color and a directional shadow. Use small
highlights for glossy surfaces and separate material planes with value
changes. Let the subject determine the number of colors. Prefer upper-left
light and preserve the source palette's identity while simplifying.

The primary object must read before any secondary motif. Keep carried
objects below or beside a face, without covering identifying features.
Honor the original emotion. Use dignity only when requested: convey it
through a steady gaze, stable posture and strong simple shapes, not extra
armor, crowns, jewelry, muscular anatomy or ornamental effects.

Use hard pixel edges on solid shapes and a transparent background. Keep
intentional glass and glow distinct from the solid edge. Keep an existing
stamped mark, painted label or letter if it identifies the subject. Leave
the background, UI, frame and pedestal to the game. Preserve the subject's
expression and the presence or absence of a face.

Output ONE isolated sprite, not a contact sheet. If the tool outputs a
larger image, keep the drawing at the visual complexity of a single
32x32 sprite enlarged by nearest neighbor; do not invent smaller details.
The generated result is a draft for direct native-grid finishing.
```

## 한 부분만 고칠 때 붙일 문장

| 수정 목표 | 추가 지시 |
| --- | --- |
| 윤곽선 강화 | `Change only the outer contour: reinforce it by one native pixel where padding allows. Preserve all existing interior colors and features. Keep transparent gaps open. Do not redraw or enlarge the subject's interior.` |
| 복잡함 줄이기 | `Merge tiny shading fragments into broad base and shadow clusters. Preserve the recognizable silhouette and the single identifying motif. Remove surface texture before removing structural features.` |
| 얼굴 가림 해소 | `Keep the entire face, eyes, muzzle and chin visible. Shrink or move the carried object below the chin or beside the body. Preserve the character's expression and identity.` |
| 위엄 보강 — 해당 콘셉트만 | `Convey solemn authority through steady eyes, a stable pose and a broad simple forehead or jaw where anatomically appropriate. Keep the tiny Isaac proportions and flat fills. Add no regalia, effects or realistic muscle detail.` |

## 참고 선택과 마무리

- 바닐라의 곧은 먹선 외곽에서는 **2픽셀**이 흔하다. 가는 도구, 안쪽 구획, 작은 틈, 기호는 소재와 빈틈에 맞춰 손으로 조절한다. [전수 측정 기준](isaac_pixel_style_guide.md#바닐라-전수-대조와-범위)
- 승인된 스타일 참고는 `docs/previews/zodiac-v4/icons/`의 개별 PNG다. 모음표는 비교용이며, 그림 하나를 수정할 때는 개별 PNG를 우선한다. 십이지의 동물 모양이나 위엄을 모든 아이템에 강요하지 않는다.
- 관찰 기록의 바닐라·다른 모드 파일은 제작 특징을 보는 읽기 전용 자료다. 그 모드의 고유 형상이나 자산을 복제하지 않는다. 더 상세한 `azure_dragon.png` 길동무 그림은 이번 저밀도 아이템 기준으로 사용하지 않는다.
- 최종 아이콘은 실제 **32×32 RGBA**로 정리한다. 일반 고체의 색면과 외곽은 알파 0 또는 255를 기본으로 하며 유리·후광·반투명 능력 표식은 각각의 목적과 배경 위 대비를 확인한다. 숫자·글자 등은 원본 정체성의 일부일 때 그 위치와 면을 보존한다.
- 1배에서 정체성·표정·소품·겹침을 보고, 4배 또는 5배 최근접 확대에서 선폭·틈·고립 픽셀을 확인한다. 밝은 배경과 어두운 배경 모두에서 확인하며, 확대본은 최종 PNG에서 만든다.
- 게임 적용을 요청받았다면 승인된 PNG를 정확한 런타임 경로에 연결하고 `python generate_xml.py`로 죽음 화면 아이콘까지 갱신한다. 해당 아이템이 업그레이드 HTML 카탈로그에 있으면 `python sync_upgrade_preview.py`도 실행한다. 게임 리소스 반영 확인에는 완전한 재시작이 필요하다.

기존 원안 프롬프트는 `previews/zodiac-v2/prompts.json`, 산군·토끼 수정 원안은 `previews/zodiac-v3/prompts.json`에 남아 있다. 4차 윤곽선 수정의 최종 픽셀 원본은 `previews/zodiac-v4/pixels.json`이다.

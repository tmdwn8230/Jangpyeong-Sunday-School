# 달란트 마을 PNG 캐릭터 파츠 (v0.290)

이 폴더에 같은 이름의 투명 PNG를 추가하고 웹앱을 새로고침하면 자동으로 읽습니다.
`manifest.json`은 모든 파츠의 실제 파일 경로와 기존 PNG 대체 그림, 헤어/앞머리 호환 규칙, 가격과 염색 레시피를 정의합니다. 기존 상품 ID·소유권·가격은 변경하지 않습니다.

## 제작 규격

- 기준: 투명 144×248 px RGBA PNG. 72×124 또는 288×496 px도 가능하지만, 한 세트 안에서는 같은 해상도를 권장합니다.
- 원점: 왼쪽 위 (0,0). 머리 중심 (72,50), 어깨 기준 (72,108), 허리 (72,176), 발바닥 (72,248). 다른 해상도는 같은 비율로 정렬하세요.
- 파일을 개별 크기로 자르지 말고 **전체 크기의 투명 캔버스**에 배치하세요. 웹앱은 크롭된 파츠의 임의 앵커를 계산하지 않습니다.
- `template-144x248.png`는 빈 캔버스입니다. `fallback/default-preview.png`는 이전 기본형 위치를 확인하는 참고 이미지입니다. 최종 그림은 아닙니다.
- CSS와 Canvas 모두 최근접 픽셀 확대(스무딩 끔)를 사용합니다.

## 기본 파일 예시

```
assets/character/
  body_base/default-boy.png
  body_base/default-girl.png
  face_expression/smile.png
  face_expression/joy.png
  face_expression/prayer.png
  face_expression/greeting.png
  back_hair/default-boy.png
  front_hair/default-boy.png
  back_hair/default-girl.png
  front_hair/default-girl.png
  bottom/default-boy.png
  bottom/default-girl.png
  top/default-boy.png
  top/default-girl.png
  shoes/default-boy.png
  shoes/default-girl.png
  hair/hippie-long/back_hair.png
  hair/hippie-long/front_hair.png
  bangs/full.png
  bangs/see.png
  bangs/side.png
  hair/hippie-long/colors/platinum-lavender/back_hair.png
  hair/hippie-long/colors/platinum-lavender/front_hair.png
  bangs/see/colors/platinum-lavender.png
  top/ref-puffer-white.png
  dress/ref-alb-white.png
  accessory/ref-cross-necklace-wood.png
  poses/prayer/body_base/default-girl.png
  poses/prayer/top/default-girl.png
  priest/stand.png
  priest/atlas.png
```

정확한 기존 상품 파일명은 manifest의 `parts`에서 확인하세요. 예시는 구조를 보여주며 실제 상품 ID에 없는 파일은 읽지 않습니다.

## 합성과 색상

레이어 순서: back_hair → body_base → face_expression → bottom → top → dress → shoes → front_hair → bangs → accessory.
원피스/전신 의상은 상의와 하의를 숨깁니다. 대머리, 반삭, 포마드, 아이비리그컷은 앞머리를 적용하지 않습니다.

일반 헤어 PNG는 애쉬 브라운 원본으로 준비하세요. 색상 전용 경로에 별도 PNG가 있으면 색조를 바꾸지 않고 그대로 표시합니다. 없는 경우 기존 공통 색상 레시피로 이미지 픽셀에만 색보정을 합니다. 세 파츠에는 공통 머리 기준 Y좌표의 그라데이션을 사용합니다. 직접 그라데이션을 그린 경우에는 동일한 컬러 키의 파일을 세 파츠에 모두 넣어 주세요.

기도·성경·인사 동작은 `poses/{pose}/{layer}/{item}.png`에 넣은 몸체와 상의/원피스의 일치하는 한 쌍으로 적용합니다. wave-2는 인사의 두 번째 프레임입니다. 신규 정면 PNG에 동작용 쌍이 없으면 무리하게 팔을 그려 넣지 않고 정면 자세를 유지합니다. 기존 대체 파츠는 미리 래스터화한 동작 PNG로 이어집니다.
주임 신부님은 별도 전용 PNG를 사용합니다. atlas는 576×1240 (4방향 × 5프레임) 또는 576×248의 PNG입니다.

## 미등록 파일

신규 PNG가 없는 동안에는 이전 독립 레이어를 PNG로 변환한 fallback 시트를 읽습니다. 학생의 아이템·달란트는 변경되지 않습니다. 파일 업로드 후 GitHub Pages 배포를 기다리고 새로고침하세요. 실제 이미지 크기가 다르면 잘못 맞춰 그리지 않고 fallback을 사용합니다.

## v0.290 개편
사용자 제공 기본 캐릭터 도트 디자인 시트를 기준으로 남녀의 기본 몸·얼굴·의상·신발·3층 헤어를 교체했습니다. ImageGen이 제작한 그림을 공통 144×248 투명 캔버스 위에 크롭/정렬한 래스터 이미지이며, 실행 중 캐릭터 모양을 코드로 그리지 않습니다.

19개 헤어 키(대머리는 3층 미표시), 앞머리 3종, 기존 14개 염색 선택지는 보유 ID와 가격을 유지합니다. hair/{id}/back_hair.png, hair/{id}/front_hair.png, bangs/{id}.png을 사용합니다. 구형 헤어의 판매 메뉴는 숨기고 이미 보유한 ID는 manifest.legacyHairAliases에 의해 해당하는 새 헤어로 표시합니다. 학생 달란트와 서버 보유 레코드는 삭제하지 않습니다.

기본 캐릭터의 얼굴은 face_expression/{boy|girl}/{smile|joy|prayer|greeting}.png입니다. 기도/성경/인사 포즈는 해당 기본 의상과 몸체의 정렬된 PNG를 사용합니다. 신규 의상은 자세에 맞춰 별도 PNG 쌍을 제공해야 합니다. 기본 의상 외의 포즈 및 방향별 전용 도트 제작은 추후 확장합니다.

염색은 별도 파일이 없는 경우 동일한 머리 기준 Y좌표/색조 레시피로 PNG의 기존 픽셀만 변환합니다. 기존 fallback 이미지에 포함된 의상은 정렬 보정을 적용하며, 신규 도트 의상 자체는 별도로 제작해야 합니다.

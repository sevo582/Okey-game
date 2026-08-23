# Uygulanan Okey Kuralları

Bu belge oyunda **kod düzeyinde uygulanan** kuralları anlatır. Her maddenin
karşısında ilgili dosya belirtilmiştir.

## Taşlar (`scripts/core/tile.gd`)

- Toplam **106 taş**:
  - 4 renk (Sarı, Mavi, Siyah, Kırmızı) × 13 sayı × **2 kopya** = 104 taş
  - **2 sahte okey** (joker sembollü taş)
- Her fiziksel taşın 0–105 arasında benzersiz bir kimliği vardır. Renk, sayı ve
  kopya bilgisi bu kimlikten hesaplanır; ağ üzerinden yalnızca bu tam sayı gider.

## Gösterge ve okey (`scripts/core/rules.gd`)

- Dağıtımdan önce desteden bir taş **gösterge** olarak açılır.
- **Gösterge sahte okey olamaz.** Sahte okey çıkarsa taş desteye rastgele bir
  yere karıştırılır ve yeniden çekilir (`deck.gd → pick_indicator`).
- **Okey**, göstergenin aynı renkten bir fazlasıdır. Gösterge 13 ise okey aynı
  rengin **1**'idir.
- Okey taşları **joker**dir: istenen her taşın yerine geçebilir. İstenirse kendi
  değeriyle de kullanılabilir.
- **Sahte okeyler joker değildir.** Göstergenin değerini taşırlar; yani gösterge
  Siyah 13 ise sahte okeyler birer Siyah 13'tür.

## Dağıtım (`scripts/core/deck.gd`, `game_engine.gd`)

- Karıştırma Fisher-Yates yöntemiyle, tohumlu bir üreteçle yapılır (aynı tohum
  aynı dağıtımı verir — testler ve tekrar üretilebilirlik için).
- **Başı çeken oyuncu 15**, diğerleri **14** taş alır.
- Dağıtım sonrası ortada **48 taş** kalır (106 − 1 gösterge − 57 dağıtılan).
- Her elde başı çeken oyuncu bir sonraki koltuğa geçer.

## Sıra ve hamleler (`scripts/core/game_engine.gd`)

- Sıra saat yönünün tersine ilerler: `0 → 1 → 2 → 3 → 0`.
- Sırası gelen oyuncu **önce taş çeker**:
  - ortadaki desteden, **ya da**
  - **solundaki** oyuncunun attığı son taşı alarak (yalnızca en üstteki taş).
- Başı çeken oyuncunun ilk turunda çekme adımı yoktur; elinde 15 taş vardır ve
  doğrudan atarak başlar.
- Ardından bir taş atar; elinde 14 taş kalır.
- **Yerden alınan taş aynı turda geri atılamaz.**
- Sırası olmayan oyuncunun hamlesi, elinde olmayan taşın atılması ve çekmeden
  atma girişimleri motor tarafından reddedilir.

## Per (`scripts/core/hand_validator.gd`, `meld_finder.gd`)

Geçerli per türleri:

| Tür | Kural | Örnek |
|---|---|---|
| **Seri** | Aynı renkten en az 3 ardışık taş | Mavi 5-6-7 |
| **Grup** | Aynı sayıdan, renkleri farklı 3 veya 4 taş | Sarı 7, Mavi 7, Siyah 7 |

- **1 taşı** hem serinin başında (`1-2-3`) hem de sonunda (`12-13-1`)
  kullanılabilir. **`13-1-2` gibi dönen seriler geçersizdir.**
- Bir grupta aynı renk iki kez bulunamaz.
- Okey (joker) eksik taşların yerine geçer.

## Bitiş

- Oyuncu taşını attıktan sonra elinde kalan **14 taşın tamamı** perlere
  ayrılabiliyorsa eli kazanır. Kontrol motor tarafından otomatik yapılır
  (oyuncunun perleri elle bildirmesi gerekmez).
- **Çift ile bitiş:** 14 taş 7 çiftten oluşuyorsa (her çift aynı renk-aynı sayı)
  el biter. Okey bir çifti tamamlayabilir; artan iki okey birlikte çift sayılır.
- **Berabere:** destede taş kalmaz ve kimse bitiremezse el berabere sonuçlanır.

### Algoritma notu

El bitiş kontrolü geri izlemeli (backtracking) aramadır: kalan **en küçük taş**
alınır ve bu taşı içeren tüm olası perler denenir. 6 ve daha uzun seriler her
zaman iki kısa seriye bölünebildiğinden (6 = 3+3, 7 = 3+4 …) yalnızca 3, 4 ve 5
taşlı perleri denemek yeterlidir. Başarısız durumlar hafızada tutulur
(memoization); 14 taşlık bir el ortalama **0,3 ms**'de çözülür.

## Puanlama (`scripts/core/rules.gd`)

| Bitiş türü | Puan |
|---|---|
| Normal (perlerle) | 1 |
| Çift ile (7 çift) | 2 |
| Okey taşını atarak bitirme | Puan **iki katına** çıkar |

- Örneğin çift el + okey atarak bitiş = 4 puan.
- Maç, bir oyuncu hedef puana ulaşınca biter (varsayılan 5; Ayarlar'dan
  değiştirilebilir).

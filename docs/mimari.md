# Mimari

## Katmanlar

```
   Arayüz (scripts/ui)
        │  sinyaller ▲ / istekler ▼
   Oturum (scripts/game, scripts/net)
        │
   Kural motoru (scripts/core)  ◄── Yapay zeka (scripts/ai)
```

**Temel ilke:** kural motoru arayüzü ve ağı bilmez. Bu sayede aynı motor tek
oyunculu oyunda doğrudan, çevrim içi oyunda ise oda sahibinin cihazında otorite
olarak kullanılır; masa ekranı her iki durumda da aynı koddur.

### 1. Kural motoru (`scripts/core`)

`OkeyGameEngine` oyunun tek yetkili kaynağıdır. Hamleleri doğrular, durumu
günceller ve olan biteni sinyallerle duyurur:

```
round_started → turn_started → tile_drawn → tile_discarded → round_ended
```

Durum iki parçaya ayrılır:
- `get_public_state()` — herkesin görebileceği bilgi (taş sayıları, yerdekiler,
  gösterge, puanlar)
- `get_private_state(seat)` — yalnızca o oyuncuya ait el

Bu ayrım çevrim içi oyunda **gizli bilginin sızmamasını** garanti eder.

### 2. Oturum katmanı (`scripts/game`, `scripts/net`)

`GameSession` arayüzün gördüğü ortak yüzdür. İki uygulaması vardır:

| | `LocalSession` | `OnlineSession` |
|---|---|---|
| Motor nerede? | Bu cihazda | Oda sahibinin cihazında |
| Rakipler | Yapay zeka | İnsanlar (+ boş koltuklarda yapay zeka) |
| Hamle akışı | Doğrudan motora | Ağ üzerinden host'a |

### 3. Arayüz (`scripts/ui`)

`GameTable` yalnızca oturum sinyallerini dinler; hangi modda olduğunu bilmez.
Taşlar, masa ve paneller tamamen `_draw()` ile çizilir — projede tek bir görsel
dosyası bile yoktur, bu yüzden her çözünürlükte keskin görünür.

**Istaka**, gerçeğindeki gibi **2 satır × 13 sütunluk bir yuva ızgarasıdır**.
Taşlar istenen yuvaya konabilir ve aralarında boşluk bırakılabilir; böylece
oyuncu perlerini gruplayarak dizer. Dolu bir yuvaya bırakılan taş için satırdaki
taşlar en yakın boşluğa doğru kaydırılır, satır doluysa iki taş yer değiştirir.
Elin düzeni el boyunca korunur; yeni el dağıtıldığında taşlar iki sıraya eşit
bölünerek yeniden dizilir.

**Yerleşim**, ekranın en-boy oranına göre hesaplanır: üst panel ile ıstaka
arasında kalan "masa şeridi" bulunur, deste bu şeridin merkezine oturur ve
atılan taş yığınları çevresine dizilir. Şerit darsa merkez öğeleri oranlı olarak
küçültülür — böylece 4:3'ten 19.5:9'a kadar tüm oranlarda masa bozulmaz.

## Çevrim içi veri akışı

```
 İstemci                    Relay sunucusu                Oda sahibi (host)
   │  {"t":"join","code":…}      │                              │
   ├────────────────────────────►│                              │
   │  {"t":"room", seat:1, …}    │                              │
   │◄────────────────────────────┤─────────────────────────────►│
   │                             │                              │
   │  hamle: {k:"action"}        │                              │
   ├────────────────────────────►├─────────────────────────────►│ motor doğrular
   │                             │      {k:"state"} (herkese)   │
   │◄────────────────────────────┤◄─────────────────────────────┤
   │      {k:"hand"} (yalnız bana)                              │
   │◄────────────────────────────┤◄─────────────────────────────┤
```

**Sunucu oyunun kurallarını bilmez.** Yalnızca odaları yönetir ve mesajları
iletir; bu yüzden çok hafiftir ve tek bir işlemcide yüzlerce odayı taşıyabilir.
Oyun mantığı tek bir yerde (host) çalıştığı için tüm oyuncular aynı oyunu görür.

### Bağlantı kopması

1. Relay, kopan oyuncunun koltuğunu **2 dakika** saklar (oturum anahtarına göre).
2. Host, oyuncunun bağlantısının koptuğunu görür; **15 saniye** sonra sıra
   beklememesi için yerine yapay zeka oynar.
3. Oyuncu aynı oturum anahtarıyla döndüğünde eski koltuğuna oturur; host masa
   durumunu ve elini kendisine gönderir, oyun kaldığı yerden devam eder.

Oturum anahtarı ilk çalıştırmada üretilip `user://settings.cfg` içinde saklanır;
uygulama tamamen kapansa bile aynı koltuğa dönülebilir.

## Yapay zeka

`HandEvaluator` bir eli puanlar: tamamlanmış perdeki taş 10, güçlü yarım perdeki
taş 4, elde tutulan okey 12 puan değerindedir.

- **Çekme:** yerdeki taş elin puanını eşiğin üzerinde artırıyorsa alınır.
- **Atma:** her taş tek tek çıkarılıp kalan elin puanı hesaplanır; en yüksek
  puanı bırakan taş atılır. Okey ağır bir ceza ile korunur.
- **Zor seviye** ayrıca sağındaki oyuncunun yerden aldığı taşları hatırlar ve
  onu besleyecek taşları atmaktan kaçınır.

Bir tur için 15 farklı el değerlendirilir. Arama durumları renk/sayı adetlerine
göre anahtarlanıp paylaşılan bir bellekte tutulduğundan bu işlem masaüstünde
yaklaşık **35 ms** sürer.

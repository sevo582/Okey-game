# Okey — Godot 4

Klasik Türk Okey oyunu. **Godot 4.3 + GDScript** ile sıfırdan yazıldı.
Tek oyunculu (yapay zekaya karşı) ve **oda kodu ile çevrim içi** oynanabilir.

- 106 taş, 4 oyuncu, gerçek kurallar (gösterge/okey, sahte okey, per kontrolü,
  7 çift ile bitiş, okey atarak bitişte çift puan)
- Üç zorluk seviyesinde yapay zeka
- Gerçek ıstaka gibi **iki sıralı**, sürükle-bırak ile dizilebilen tas rafı
- Akıcı animasyonlar (dağıtma, çekme, atma)
- Oda oluştur / koda göre katıl, 4 oyuncu tamamlanınca otomatik başlama
- Bağlantı koparsa aynı koltuğa geri dönebilme
- Harici görsel/ses dosyası yok: taşlar, masa ve ses efektleri kod ile üretilir

![Oyun masası](docs/ekran-goruntuleri/oyun-masasi.png)

---

## Hızlı başlangıç

```bash
# 1. Godot 4.3+ ile projeyi aç
godot --path .            # veya Godot'u açıp project.godot dosyasını seç

# 2. Testleri çalıştır (isteğe bağlı)
GODOT=/yol/godot ./run_tests.sh

# 3. Çevrim içi oynamak için oda sunucusunu başlat
godot --headless --path . --script res://server/relay_server.gd -- --port 9080
```

Tek oyunculu mod için sunucuya gerek yoktur; **Tek Oyuncu** düğmesi yeterlidir.

---

## Telefonda / tarayıcıda oynama

Depoda **hazır web sürümü** vardır (`docs/oyna/`). GitHub Pages'i açtığınızda
iPhone, Android ve masaüstü tarayıcılarda kurulum olmadan oynanır:

> Settings → Pages → Source: *Deploy from a branch* → dal: bu dal, klasör: **`/docs`**
> → adres: `https://sevo582.github.io/Okey-game/oyna/`

Telefonu yan çevirin; **Paylaş → Ana Ekrana Ekle** ile tam ekran uygulama gibi
çalışır. Ayrıntılar ve çevrim içi oyun için: [docs/iphone.md](docs/iphone.md).

Yeniden derlemek için: `GODOT=/yol/godot ./build_web.sh`

---

## Nasıl oynanır?

| Eylem | Nasıl |
|---|---|
| Taş çekmek | Ortadaki desteye ya da **solunuzdaki** oyuncunun taş yığınına dokunun |
| Taş atmak | Taşı seçip yukarı sürükleyin, seçili taşa tekrar dokunun ya da **Taşı At** düğmesini kullanın |
| Sıralamak | Taşları **iki sıralı ıstakada** sürükleyip bırakın; **Sırala** düğmesi perleri öne alarak otomatik dizer |
| İpucu | **İpucu** düğmesi tamamlanmış perleri yeşil, bitirici taşı altın çerçeveyle gösterir |

Masa gerçek bir Okey masası gibi düzenlenir: siz her zaman **alttasınız**,
sıra saat yönünün tersine ilerler ve **solunuzdaki** oyuncunun attığı taşı
alabilirsiniz.

---

## Çevrim içi oyun

1. Bir oyuncu **Oda Oluştur** der; sistem 6 haneli benzersiz bir kod üretir
   (örn. `K7M2QP`). Karıştırılması kolay harfler (I, O, 0, 1) kullanılmaz.
2. Diğerleri **Odaya Katıl** ekranından bu kodu girer.
3. Oda en fazla 4 oyuncu alır; **4 oyuncu tamamlanınca oyun otomatik başlar.**
   Oda sahibi dilerse eksik koltukları yapay zeka ile doldurup erken başlatabilir.
4. Hamleler gerçek zamanlı olarak tüm oyunculara yansır.
5. Bağlantısı kopan oyuncunun koltuğu 2 dakika saklanır; oyuncu geri
   döndüğünde eli ve masa durumu kendisine gönderilir, oyun kaldığı yerden
   devam eder. Kısa kopmalarda yerine geçici olarak yapay zeka oynar.

Sunucu adresi **Ayarlar** ekranından değiştirilebilir (varsayılan
`ws://127.0.0.1:9080`). Kurulum ayrıntıları: [docs/sunucu.md](docs/sunucu.md).

---

## Proje yapısı

Her dosyanın görevi:

### `scripts/core/` — Oyunun kuralları (arayüzden ve ağdan bağımsız)
| Dosya | Görevi |
|---|---|
| `tile.gd` | Taş modeli. 106 taşın kimlik ⇄ renk/sayı/kopya dönüşümü, sahte okey tanımı |
| `rules.gd` | Gösterge'den okeyi belirleme, taşların "etkin" değeri, puanlama sabitleri |
| `deck.gd` | Deste: tohumlu karıştırma, gösterge seçimi, 15/14 dağıtım |
| `meld.gd` | Bir "per"in (seri / grup / çift) veri modeli |
| `meld_finder.gd` | Per arama altyapısı — doğrulayıcı ve değerlendirici bunu ortak kullanır |
| `hand_validator.gd` | El bitiş kontrolü: geri izlemeli arama, joker desteği, 7 çift |
| `hand_evaluator.gd` | El puanlama (yapay zeka kararları ve arayüz ipucu için) |
| `player.gd` | Bir oyuncunun durumu (el, puan, bağlantı) |
| `game_engine.gd` | Oyun akışının tek yetkili kaynağı: sıra, çekme/atma, bitiş, puan |

### `scripts/game/` — Oturum katmanı
| Dosya | Görevi |
|---|---|
| `game_session.gd` | Arayüzün gördüğü ortak arayüz (yerel/çevrim içi farkını gizler) |
| `local_session.gd` | Tek oyunculu oturum: motoru bu cihazda çalıştırır, yapay zekayı işletir |

### `scripts/ai/`
| Dosya | Görevi |
|---|---|
| `ai_player.gd` | Yapay zeka: çekme kaynağı seçimi, atılacak taş kararı, 3 zorluk seviyesi |

### `scripts/net/` — Çevrim içi oyun
| Dosya | Görevi |
|---|---|
| `net_protocol.gd` | İstemci ⇄ sunucu mesaj sözleşmesi ve hata metinleri |
| `room_code.gd` | 6 haneli oda kodu üretimi, düzeltme ve doğrulama |
| `network_client.gd` | WebSocket istemcisi (autoload `Net`): oda işlemleri, yeniden bağlanma |
| `online_session.gd` | Çevrim içi oturum: oda sahibi otorite, durum yayını, kopan oyuncu yönetimi |

### `scripts/ui/` — Arayüz
| Dosya | Görevi |
|---|---|
| `ui_theme.gd` | Tüm renk paleti ve arayüz biçimleri (tek noktadan yönetim) |
| `tile_view.gd` | Tek bir taşın çizimi: sayı, nokta, okey rozeti, kapalı yüz, vurgular |
| `tile_rack.gd` | Istaka: **2 sıra × 13 yuvalı** ızgara, sürükle-bırak sıralama, seçme ve atma |
| `table_background.gd` | Masa zemini: ahşap çerçeve, yeşil çuha, merkez halesi |
| `seat_panel.gd` | Oyuncu paneli: ad, puan, taş sayısı, sıra ışığı, bağlantı durumu |
| `deck_view.gd` | Ortadaki deste ve gösterge taşı |
| `discard_pile_view.gd` | Atılan taş yığını ("yer"); soldaki yığın tıklanabilir olur |
| `game_table.gd` | Masa ekranının beyni: yerleşim, animasyonlar, girdi, ipucu, sonuç ekranı |
| `main_menu.gd` | Ana menü, ayarlar ve "odaya katıl" pencereleri |
| `lobby.gd` | Oda lobisi: kod paylaşımı, oyuncu listesi, otomatik başlama |

### `scripts/autoload/` — Otomatik yüklenen tekiller
| Dosya | Görevi |
|---|---|
| `game_settings.gd` | Kalıcı ayarlar (ad, ses, zorluk, sunucu, oturum anahtarı) |
| `audio_manager.gd` | Ses efektlerini kod ile üretir ve çalar (harici dosya yok) |
| `scene_router.gd` | Sahne geçişleri (kararma efekti) ve sahneler arası veri taşıma |

### `server/`
| Dosya | Görevi |
|---|---|
| `relay_core.gd` | Oda sunucusunun çekirdeği: odalar, koltuklar, mesaj iletimi, yeniden bağlanma |
| `relay_server.gd` | Sunucuyu çalıştıran ince kabuk (`--port`, `--bind`) |

### `scenes/`
| Dosya | Görevi |
|---|---|
| `ui/main_menu.tscn` | Ana menü düzeni |
| `ui/lobby.tscn` | Oda lobisi düzeni |
| `game/game_table.tscn` | Oyun masası (düzen `game_table.gd` içinde ekran oranına göre kurulur) |

### `tests/`
| Dosya | Görevi |
|---|---|
| `test_framework.gd` | Küçük test çerçevesi (bağımlılık yok) |
| `run_tests.gd` | Birim testlerini bulup çalıştıran koşucu |
| `test_tiles.gd` / `test_rules.gd` / `test_validator.gd` / `test_engine.gd` / `test_ai.gd` | Taş, kural, per, motor ve yapay zeka testleri |
| `test_rack.gd` | Istakanın yuva mantığı: iki sıraya bölme, düzenin korunması, kaydırma |
| `run_smoke.gd` | Uçtan uca test: gerçek sahne ağacında tam eller oynanır |
| `run_net_test.gd` | Oda protokolü testi (sunucu + istemciler aynı süreçte) |
| `run_online_test.gd` | Çevrim içi oyun testi: host + uzak oyuncu + yapay zeka |

### Yayınlama
| Dosya | Görevi |
|---|---|
| `export_presets.cfg` | Web dışa aktarma ayarı (iOS Safari için tek iş parçacıklı) |
| `build_web.sh` | Web sürümünü derleyip `docs/oyna/` klasörüne koyar |
| `docs/oyna/` | Yayına hazır web sürümü (GitHub Pages ile sunulur) |

### `tools/`
| Dosya | Görevi |
|---|---|
| `capture_screens.gd` | Ekran görüntüsü alma aracı (arayüz değişikliklerini gözle doğrulamak için) |

---

## Testler

```bash
GODOT=/yol/godot ./run_tests.sh
```

Dört aşama çalışır ve hepsi geçmezse çıkış kodu 1 olur:

| Aşama | Ne doğrular |
|---|---|
| Birim testleri | 2295 kontrol: taş modeli, kurallar, per doğrulama, motor, yapay zeka, ıstaka |
| Duman testi | Arayüz + oturum + motor + yapay zekanın birlikte tam el oynaması |
| Oda protokolü | Oda oluşturma/katılma, doluluk, mesaj iletimi, yeniden bağlanma |
| Çevrim içi oyun | Host otoritesi, gizli el gizliliği, kural dışı hamlenin reddi |

---

## Uygulanan kurallar

Ayrıntılı liste: [docs/kurallar.md](docs/kurallar.md). Özet:

- **106 taş:** 4 renk × 13 sayı × 2 kopya + 2 sahte okey
- **Gösterge:** desteden açılır (sahte okey gösterge olamaz). **Okey**, göstergenin
  bir fazlasıdır; 13 açılırsa okey aynı rengin 1'idir
- **Sahte okey** joker değildir; göstergenin değerini taşır
- **Dağıtım:** başı çeken 15, diğerleri 14 taş; ortada 48 taş kalır
- **Per:** aynı renkten en az 3 ardışık taş (seri) veya aynı sayıdan farklı
  renkte 3-4 taş (grup). `12-13-1` geçerli, `13-1-2` geçersizdir
- **Bitiş:** atıştan sonra kalan 14 taşın tamamı perlere ayrılıyorsa el biter
- **Çift ile bitiş:** 7 çift = 2 puan
- **Okey atarak bitiş:** puan iki katına çıkar
- Yerden alınan taş aynı turda geri atılamaz
- Deste biterse el berabere sonuçlanır

---

## Bilinen sınırlar

- Oda sahibi kalıcı olarak ayrılırsa oyun motoru onun cihazında çalıştığı için
  oda kapanır ve kalan oyuncular bilgilendirilir (host devri yapılmaz).
- Relay sunucusu şifreleme kullanmaz (`ws://`). İnternet üzerinde açık
  kullanım için sunucuyu bir ters vekil (nginx/Caddy) arkasında `wss://`
  ile yayınlayın — bkz. [docs/sunucu.md](docs/sunucu.md).

## Ekran görüntüleri

| Ana menü | Geniş telefon (19.5:9) |
|---|---|
| ![Ana menü](docs/ekran-goruntuleri/ana-menu.png) | ![Geniş ekran](docs/ekran-goruntuleri/genis-ekran.png) |

Görüntüler şu komutla tazelenir:

```bash
xvfb-run -a godot --path . --script res://tools/capture_screens.gd \
    --rendering-driver opengl3 --resolution 1280x720 -- --out /tmp/okey
```

## Mimari

Katmanlar ve veri akışı: [docs/mimari.md](docs/mimari.md).

# iPhone / iPad'de oynama

iPhone'da oynamanın en kolay yolu **web sürümüdür**: App Store'a girmeye,
Mac'e veya Apple geliştirici hesabına gerek yoktur. Oyun Safari'de tam hızda
çalışır ve ana ekrana eklenip uygulama gibi kullanılabilir.

Depoda hazır web sürümü **`docs/oyna/`** klasöründedir; tek yapmanız gereken
onu yayınlamak.

---

## 1. Yayınlama (bir kerelik, ~1 dakika)

GitHub Pages ücretsizdir ve ek kurulum istemez:

1. GitHub'da depoyu açın → **Settings** (Ayarlar)
2. Sol menüden **Pages**
3. **Source** (Kaynak): `Deploy from a branch`
4. **Branch**: `claude/godot-okey-game-217knl` — klasör olarak **`/docs`** seçin
5. **Save** deyin ve 1-2 dakika bekleyin

Adresiniz şu olur:

```
https://sevo582.github.io/Okey-game/oyna/
```

> Dalı `main`'e birleştirirseniz aynı adımları `main` dalı için yapın.

## 2. iPhone'da açma

1. Bu adresi **Safari**'de açın (ilk açılışta ~10-20 MB indirir, sonra önbellekte kalır)
2. Telefonu **yan çevirin** — oyun yatay tasarlanmıştır
3. **Paylaş → Ana Ekrana Ekle** derseniz tam ekran, uygulama gibi açılır
   (Safari'nin adres çubuğu görünmez)

Dokunmatik kullanım hazırdır:

| Eylem | Nasıl |
|---|---|
| Taş çekme | Ortadaki desteye veya solunuzdaki taş yığınına dokunun |
| Taş seçme | Taşa bir kez dokunun (yukarı kalkar) |
| Taş atma | Seçili taşa tekrar dokunun, ıstakadan yukarı sürükleyin ya da **Taşı At**'a basın |
| Dizme | Taşı basılı tutup iki sıralı ıstakada istediğiniz yuvaya sürükleyin |

iPhone 11 (yatay 812×375 mantıksal piksel) için düzen doğrulanmıştır.

---

## 3. Çevrim içi oynamak isterseniz

Tek oyunculu mod tarayıcıda **sunucusuz** çalışır. Arkadaşlarınızla oda kurmak
için iki seçenek var:

### a) Aynı wifi ağında (en kolay)

Bilgisayarınızda hem oda sunucusunu hem de web sayfasını yayınlayın:

```bash
# 1. Oda sunucusu
godot --headless --path . --script res://server/relay_server.gd -- --port 9080

# 2. Web sayfası (ayrı bir terminalde)
cd docs/oyna && python3 -m http.server 8080
```

Telefondan `http://BILGISAYAR_IP:8080` adresini açın (örn. `http://192.168.1.20:8080`),
oyunda **Ayarlar → sunucu adresi** alanına `ws://192.168.1.20:9080` yazın.

### b) İnternet üzerinden (GitHub Pages ile)

GitHub Pages **https** kullanır; tarayıcılar https sayfasından şifresiz
`ws://` bağlantısına izin vermez. Bu yüzden oda sunucusunu **`wss://`** ile
yayınlamanız gerekir — nginx/Caddy ile TLS kurulumu
[docs/sunucu.md](sunucu.md) içinde anlatıldı. Ayarlar ekranına
`wss://sunucunuz.com` yazmanız yeterli olur.

---

## 4. Web sürümünü yeniden derlemek

Kodda değişiklik yaptığınızda:

```bash
GODOT=/yol/godot ./build_web.sh
```

Betik `docs/oyna/` klasörünü günceller; değişikliği gönderdiğinizde
GitHub Pages birkaç dakika içinde yeni sürümü yayınlar.

> **Önemli:** Dışa aktarma ayarında **Thread Support kapalıdır**
> (`export_presets.cfg` → `variant/thread_support=false`). iOS Safari çok iş
> parçacıklı (SharedArrayBuffer) yapıları kısıtladığı için bu ayar zorunludur;
> açarsanız oyun iPhone'da açılmaz.

---

## 5. Gerçek bir iOS uygulaması (.ipa) istersem?

Mümkün ama maliyetli:

| Gereken | Neden |
|---|---|
| macOS + Xcode | Godot iOS için bir Xcode projesi üretir, derlemeyi Xcode yapar |
| Apple Developer hesabı | Ücretsiz hesapla imzalanan uygulama **7 günde bir** yenilenmelidir; App Store veya kalıcı kurulum için yıllık 99 $ |

Sadece kendiniz ve arkadaşlarınız oynayacaksa web sürümü pratikte aynı işi
görür: kurulum yok, güncelleme anında, ana ekrana eklenince uygulamadan farkı
hissedilmez.

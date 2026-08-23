# Oda (relay) sunucusu

Çevrim içi oyun, oyuncular arasındaki mesajları ileten küçük bir WebSocket
sunucusu üzerinden çalışır. Sunucu oyunun kurallarını bilmez; odaları yönetir ve
mesajları iletir.

## Çalıştırma

```bash
# Varsayılan port 9080
godot --headless --path . --script res://server/relay_server.gd

# Başka bir port ve yalnızca yerel ağ
godot --headless --path . --script res://server/relay_server.gd -- --port 9090 --bind 0.0.0.0
```

Sunucu, oyunun kendi proje dosyalarını kullanır; ayrı bir kurulum gerekmez.
Aynı makinede hem sunucu hem oyun çalıştırılabilir.

## İstemci ayarı

Oyunda **Ayarlar → Çevrim içi sunucu adresi** alanına sunucunun adresi yazılır:

| Durum | Adres |
|---|---|
| Aynı bilgisayar | `ws://127.0.0.1:9080` |
| Yerel ağ | `ws://192.168.1.20:9080` |
| İnternet (TLS ile) | `wss://okey.ornek.com` |

## Sistem servisi olarak (Linux)

`/etc/systemd/system/okey-relay.service`:

```ini
[Unit]
Description=Okey oda sunucusu
After=network.target

[Service]
Type=simple
User=okey
WorkingDirectory=/opt/okey
ExecStart=/usr/local/bin/godot --headless --path /opt/okey --script res://server/relay_server.gd -- --port 9080
Restart=always

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl enable --now okey-relay
```

## TLS (wss://) için ters vekil

Sunucu şifreleme yapmaz. İnternete açarken bir ters vekil kullanın:

```nginx
server {
    listen 443 ssl;
    server_name okey.ornek.com;

    ssl_certificate     /etc/letsencrypt/live/okey.ornek.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/okey.ornek.com/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:9080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 600s;   # oyun sırasında bağlantı düşmesin
    }
}
```

İstemcilerin ayar alanına `wss://okey.ornek.com` yazılır.

## Davranış ayarları

`server/relay_core.gd` içindeki sabitler:

| Sabit | Varsayılan | Anlamı |
|---|---|---|
| `MAX_PLAYERS` | 4 | Bir odadaki en fazla oyuncu |
| `RECONNECT_GRACE` | 120 sn | Kopan oyuncunun koltuğunun saklanma süresi |
| `ROOM_TTL` | 300 sn | Tamamen boşalan odanın silinme süresi |
| `HANDSHAKE_TIMEOUT` | 8 sn | WebSocket el sıkışması için tanınan süre |

## Kaynak kullanımı

Sunucu yalnızca JSON metinlerini iletir; oyun hesabı yapmaz. Bir oda için tipik
trafik hamle başına birkaç kilobayttır, bu yüzden en küçük sanal sunucular bile
yüzlerce odayı rahatlıkla taşır.

## Sorun giderme

| Belirti | Olası sebep |
|---|---|
| "Sunucuya bağlanılamadı" | Sunucu çalışmıyor, port kapalı ya da adres yanlış |
| "Böyle bir oda bulunamadı" | Kod yanlış yazıldı veya oda boşaldığı için silindi |
| "Bu odada oyun çoktan başladı" | Oyun başladıktan sonra yalnızca eski oyuncular dönebilir |
| Oda kapandı bildirimi | Oda sahibi kalıcı olarak ayrıldı (oyun motoru onun cihazındaydı) |

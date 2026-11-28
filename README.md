# Kova iOS (GitHub Actions `.ipa` + Bulut Arka Uç — Tailscale Gerekmez)

**Programı Yazan:** ADNAN YILMAZ

Bu depo iki şeyi **Mac/Xcode ve Tailscale olmadan**, tamamen ücretsiz araçlarla tek yerden yapmanı sağlar:
1. **GitHub Actions** üzerinden gerçek bir **iOS `.ipa` uygulaması** (`Kova-iOS.ipa`) derler (otomatik Fotoğraflar/Galeriye kaydetme + 8 biçim).
2. **Bulut Arka Ucu (`backend/Dockerfile`)** Render veya Railway'e tek tıkla kurup sabit bir `https://...` adresi verir — tıpkı Instdown gibi **Tailscale'siz ve bilgisayarın kapalıyken bile** iPhone'dan çalışır.

## 1. Adım — GitHub'da `.ipa` Dosyasını Üret (Mac Gerekmez)

1. GitHub'da yeni (istersen **Private**) bir depo aç ve bu klasörün içindeki tüm dosyaları (`.github`, `ios`, `backend`, `render.yaml`, `README.md`) o depoya yükle.
2. Depoda **Actions** sekmesine gir → **Build Kova iOS (.ipa)** iş akışının bitmesini bekle (yaklaşık 2–3 dakika).
3. İşlem bitince sayfanın altındaki **Artifacts** bölümünden **`Kova-iOS-IPA`** dosyasını indir (`Kova-iOS.ipa`).
4. `Kova-iOS.ipa` dosyasını Windows bilgisayarından **Sideloadly** veya **AltStore / SideStore** ile iPhone'una kur.

## 2. Adım — Tailscale'siz Sabit Sunucu (Render — Ücretsiz)

1. [render.com](https://render.com) üzerinde GitHub hesabınla giriş yap.
2. **New → Blueprint** (veya **Web Service**) seçip aynı GitHub deponu bağla.
3. `KOVA_PIN` ortam değişkenini kendi belirlediğin 6 haneli bir şifre yap ve **Deploy** et.
4. Render sana kalıcı bir HTTPS adresi verecek (ör. `https://kova-mobil-api.onrender.com`).

## 3. Adım — iPhone'da Kullan

1. iPhone'da kurduğun **Kova** uygulamasını aç → **Ayarlar** sekmesine Render'ın verdiği `https://...` adresini ve belirlediğin **PIN**'i yaz.
2. Artık Tailscale'siz, bilgisayarı açmadan, 4G/5G veya Wi-Fi'dan bağlantı yapıştırıp MP4 videoları doğrudan **Fotoğraflar (Galeri)** uygulamasına, MP3/M4A/FLAC müzikleri **Dosyalar → Kova** klasörüne indirebilirsin.

## Kullanım Notu

Kova; kendi videolarını, izin aldığın içerikleri ve Creative Commons gibi serbest lisanslı medyaları kaydetmen için hazırlanmıştır. DRM korumalı veya üyelere özel içerikleri indirmez.

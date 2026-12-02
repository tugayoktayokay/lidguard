# LidGuard

**Diller:** [English](README.md) | **Türkçe**

**Hall (kapak) sensörü arızalı Apple Silicon MacBook’lar (M1/M2/M3/M4) için native macOS menü çubuğu uygulaması.**

MacBook’unuzun kapak sensörü bozulduğunda ekran kapağı kapatsanız bile açık kalır, cihaz kilitlenmez ve çantada pil tükenir. M1 MacBook Air (A2337) modelinde ne menteşe açı sensörü (Lid Angle Sensor) ne de SPU ivmeölçer/jiroskop bulunur — geriye kalan tek pasif dahili sensör **Ortam Işığı Sensörüdür**.

LidGuard bu sensörü **doğrudan macOS IOKit API’si üzerinden sıfır alt süreçle** okur ve 3 katmanlı yanlış tetikleme korumasıyla kapağı kapattığınızda cihazınızı güvenle uyutur.

---

## Öne Çıkan Özellikler

- **%100 Native Swift (AppKit + IOKit):** Sürekli `bash` / `ioreg` süreci açmaz; sadece dahili MacBook ekran panelini (`IOMFBSupports2DBL`) okuyarak harici monitörlerin sabit `65536` (`1.00 lux`) maskelemesini engeller.
- **3 Katmanlı Yanlış Tetikleme Koruması:**
  1. **Klavye / Trackpad Koruması:** Son 2.5 saniye içinde etkileşim varsa karanlık odada bile uyutmaz.
  2. **Karanlık Oda (Ani Düşüş) Koruması:** Oda zaten karanlıksa uyutmaz; sadece ışık birden kapak kapanma seviyesine düştüğünde tetiklenir.
  3. **Uyku Sonrası Bekleme:** Uyandıktan sonra 10 saniye boyunca tekrar uyutmaz (uyku döngüsüne girmez).
- **Sade Menü Çubuğu Arayüzü:** Tek tıkla Duraklat/Başlat, canlı lux göstergesi, hassasiyet ön ayarları, tek tıkla **Kalibre Et**, **Gelişmiş & Tanılama** alt menüsü, **Oturum Açılışında Başlat** ve **Hakkında** penceresi.
- **Çoklu Dil Desteği:** Otomatik (Sistem), English, Türkçe, Deutsch, Español, Français.
- **İzole Test Modu (Dry-Run):** Mac’inizi gerçekten uyutmadan canlı sensörle test edebilirsiniz.

---

## Kurulum

### Seçenek 1 — Hazır Uygulamayı İndir (Önerilen)

1. [GitHub Releases](https://github.com/tugayoktayokay/lidguard/releases/latest) sayfasından `LidGuard-macOS-arm64.zip` dosyasını indirin.
2. Zip’i açıp `LidGuard.app` dosyasını `/Applications` klasörüne taşıyın.
3. İlk açılışta ad-hoc imza nedeniyle Gatekeeper uyarısı çıkarsa uygulamaya sağ tıklayıp **Aç** deyin.
4. Menü çubuğundaki `🌙` ikonundan **Oturum Açılışında Başlat** seçeneğini işaretleyin.

### Seçenek 2 — Kaynaktan Derle

```bash
git clone https://github.com/tugayoktayokay/lidguard.git
cd lidguard
./scripts/build-app.sh
open dist/LidGuard.app
```

---

## İzole Test (Mac’i Uyutmadan)

### 1. Birim Testleri
```bash
swift test
```

### 2. Tek Seferlik Canlı Sensör Ölçümü
```bash
/Applications/LidGuard.app/Contents/MacOS/LidGuard --probe
```

### 3. Canlı Dry-Run Test Modu (Asla Uyutmaz)
```bash
/Applications/LidGuard.app/Contents/MacOS/LidGuard --dry-run
```
Menü çubuğunda `🧪` ikonu görünür. Kameranın yanındaki ışık sensörünü parmağınızla ~2–3 saniye kapatıp klavyeye dokunmadan beklediğinizde bilgisayar uyumaz; bip sesi verir ve **Gelişmiş & Tanılama** altında tetiklenme zamanını yazar.

---

## Sık Sorulanlar

**Kapağı açınca ekran neden otomatik uyanmıyor?**  
`pmset sleepnow` tam sistem uykusuna geçer (çantada pil tüketmemesi için). Hall sensörü arızalı olduğundan kapağı açtıktan sonra klavyeden herhangi bir tuşa veya Touch ID’ye basarak uyandırmanız gerekir.

**Geliştirici:** Tugay Oktay Okay • **Lisans:** [MIT](LICENSE)

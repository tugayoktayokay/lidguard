<div align="center">

<img src="assets/banner.svg" alt="LidGuard Banner" width="100%" />

<br/>

[English](README.md) · **Türkçe**

<p>
  <a href="https://github.com/tugayoktayokay/lidguard/releases/latest">
    <img src="https://img.shields.io/github/v/release/tugayoktayokay/lidguard?style=for-the-badge&color=6366f1&label=%C4%B0ndir" alt="Son Sürüm" />
  </a>
  <img src="https://img.shields.io/badge/macOS-13%2B-0ea5e9?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Apple%20Silicon-M1%20%E2%80%93%20M4-10b981?style=for-the-badge" alt="Apple Silicon M1-M4" />
  <img src="https://img.shields.io/badge/Swift-Native%20IOKit-f97316?style=for-the-badge&logo=swift&logoColor=white" alt="Swift Native IOKit" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/Lisans-MIT-64748b?style=for-the-badge" alt="MIT Lisansı" />
  </a>
</p>

<h3>
  Hall (kapak) sensörü arızalı Apple Silicon MacBook’larda otomatik kapak uykusunu native, sessiz ve güvenli şekilde geri kazandırır.
</h3>

<p>
  <a href="https://github.com/tugayoktayokay/lidguard/releases/latest"><b>⬇ LidGuard.app İndir</b></a>
  &nbsp;·&nbsp;
  <a href="#nas%C4%B1l-%C3%A7al%C4%B1%C5%9F%C4%B1r">Nasıl Çalışır?</a>
  &nbsp;·&nbsp;
  <a href="#i%CC%87zole-test-maci-uyutmadan">Dry-Run Test Modu</a>
  &nbsp;·&nbsp;
  <a href="#kurulum">Kurulum</a>
</p>

</div>

---

## Önizleme

<div align="center">
  <img src="assets/menubar-preview.svg" alt="LidGuard Menü Çubuğu Önizleme" width="820" />
</div>

---

## Neden LidGuard?

MacBook’un Hall (mıknatıs) sensörü bozulduğunda — veya değişen ekranda kapak mıknatısı eksik kaldığında — kapağı kapatsanız bile ekran açık kalır, sistem kilitlenmez ve çantada pil tükenir.

**M1 MacBook Air (A2337)** modelinde ne menteşe **Lid Angle Sensor** (M2 Air / M1 Pro 14" ile geldi) ne de dahili **SPU ivmeölçer** bulunur. Geriye kalan tek pasif dahili sensör **Ortam Işığı Sensörüdür**.

### Öne Çıkan Özellikler

- **Native IOKit Sensör Okuma:** `AmbientBrightness` değerini alt süreç açmadan doğrudan dahili ekran borusundan (`IOMFBSupports2DBL`) okur; CPU ve pil tüketimi sıfıra yakındır.
- **Clamshell / Harici Monitör Uyumlu:** Harici ekran bağlıyken (`CGDisplayIsBuiltin == 0`) uyutmayı otomatik duraklatır ve monitörü çıkardığınız anda tekrar devreye alır; ayrıca harici/boş ekran borularını filtreleyerek gerçek `0.00 lux` değerini yakalar.
- **4 Katmanlı Yanlış Tetikleme Koruması:** Harici ekran duraklatması, klavye/trackpad aktivite kilidi (`≥ 2.5sn`), karanlık oda ani-düşüş filtresi ve uyku sonrası 10 saniye bekleme.
- **Sade Menü Çubuğu Deneyimi:** Canlı lux göstergesi, tek tıkla Duraklat/Başlat, tek tıkla Kalibrasyon, izole Dry-Run Test Modu, Oturum Açılışında Başlat ve 5 dil (**Otomatik**, English, Türkçe, Deutsch, Español, Français).

---

## Nasıl Çalışır?

```mermaid
flowchart LR
    A["Dahili Ekran Borusu<br/>IOKit AmbientBrightness"] --> B{"Eşik<br/>Altında mı?"}
    B -- Hayır --> C["Sayacı Sıfırla<br/>Ortam Aydınlık"]
    B -- Evet --> D{"4 Katmanlı Koruma<br/>• Harici Ekran Yok mu?<br/>• Ani Düşüş mü?<br/>• Boşta ≥ 2.5sn?<br/>• Uyku Beklemesi OK?"}
    D -- Engellendi --> E["Uyanık Kal<br/>(Yanlış Uyku Yok)"]
    D -- Geçti --> F{"3 Ardışık<br/>Ölçüm (~1.8sn)?"}
    F -- Evet --> G["Dry-Run: Bip + Kayıt<br/>Normal: pmset sleepnow"]
```

---

## Kurulum

### Seçenek 1 — Hazır Uygulamayı İndir (Önerilen)

1. [**GitHub Releases**](https://github.com/tugayoktayokay/lidguard/releases/latest) sayfasından **`LidGuard-macOS-arm64.zip`** dosyasını indirin.
2. Zip’i açıp **`LidGuard.app`** dosyasını `/Applications` klasörüne sürükleyin.
3. İlk açılışta **`LidGuard.app` → Sağ Tık → Aç** deyin *(açık kaynak ad-hoc imza)*.
4. Menü çubuğundaki **`🌙`** ikonundan **Oturum Açılışında Başlat** seçeneğini işaretleyin.

### Seçenek 2 — Kaynaktan Derle

```bash
git clone https://github.com/tugayoktayokay/lidguard.git
cd lidguard
./scripts/build-app.sh
open dist/LidGuard.app
```

---

## İzole Test (Mac’i Uyutmadan)

| Mod | Komut | Ne Yapar? |
| :--- | :--- | :--- |
| **Birim Testleri** | `swift test` | 12 deterministik testi (kapak kapama, clamshell/harici ekran koruması, karanlık odada yazı yazma, uyku sonrası bekleme, dry-run, LaunchAgent, 5 dil) ~4 ms’de çalıştırır. |
| **Canlı Sensör Ölçümü** | `/Applications/LidGuard.app/Contents/MacOS/LidGuard --probe` | Dahili ekran lux değerini + HID boşta süresini yazdırıp çıkar. |
| **Canlı Dry-Run Modu** | `/Applications/LidGuard.app/Contents/MacOS/LidGuard --dry-run` | **`🧪`** ikonuyla başlar. Kameranın yanındaki sensörü ~2sn kapatınca **uyutmadan** bip sesi verir ve kaydeder. |

---

<details>
<summary><b>Teknik Detaylar & SSS</b></summary>

<br/>

- **Kapağı açınca ekran neden otomatik uyanmıyor?**  
  `pmset sleepnow` çantada pil bitmemesi için tam sistem uykusuna geçer. Hall sensörü bozuk olduğundan kapağı açtıktan sonra herhangi bir tuşa veya Touch ID’ye basarak uyandırmanız gerekir.
- **Uygulamayı başka klasöre taşırsam otomatik başlatma bozulur mu?**  
  Hayır. LidGuard açılışta `~/Library/LaunchAgents/com.tugayoktayokay.lidguard.plist` içindeki uygulama yolunu otomatik günceller.
- **Desteklenen Diller:** Otomatik (Sistem), English, Türkçe, Deutsch, Español, Français.

</details>

---

<div align="center">
  Swift & IOKit ile <b>Tugay Oktay Okay</b> tarafından geliştirildi · <a href="LICENSE">MIT Lisansı</a>
</div>

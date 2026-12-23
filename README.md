# RSV Bərpa

Sony kamerasının yarımçıq qalmış `.RSV` çəkilişlərini adi MP4-ə çevirən Mac proqramı.
Görüntü yenidən sıxılmır, ona görə keyfiyyət itmir. Karta heç nə yazılmır.

## Yükləmək

**[RSV-Berpa-1.0.dmg yüklə](https://github.com/sarkhanabdullayev83-max/rsv-berpa/releases/latest/download/RSV-Berpa-1.0.dmg)** (17 MB)

Tələb: Apple Silicon (M seriyalı) Mac, macOS 27.2 və ya daha yeni.

1. `.dmg` faylını açın, "RSV Bərpa" ikonunu Applications qovluğuna sürüşdürün.
2. Proqramın Apple imzası yoxdur. İlk açılışda macOS onu bloklasa: System Settings → Privacy & Security → **Open Anyway**.

## Necə istifadə olunur

1. Applications qovluğundan **RSV Bərpa** proqramını açın.
2. Kartı taxın: proqram yarımçıq çəkilişi və ona uyğun sağlam videonu özü tapır.
   (Fayl Mac-dadırsa, **+** düyməsi ilə seçin və ya pəncərəyə sürüşdürün.)
3. **Bərpa et** düyməsini basın. Sonda bütün kadrlar avtomatik yoxlanılır.
4. Nəticə `Movies/RSV-berpa` qovluğundadır. Mövcud faylın üzərinə yazılmır, yeni ad verilir.

Uyğun nümunə tapılmasa: kameranı eyni ayarlara qoyub **başqa kartla** 1 dəqiqəlik video çəkin və onu seçin.

## Məhdudiyyətlər

- Sony FX3, Full HD 50p (H.264) çəkilişləri ilə yoxlanılıb. Başqa kamera və formatlar (4K, HEVC) sınaqdan keçməyib.
- Səsin dodaqla uyğunluğunu proqram yoxlaya bilmir.
- Bu Mac üçün yığılıb (Apple Silicon, macOS 27.2 və yuxarı). Apple imzası yoxdur, başqa Mac-da ilk açılışda icazə vermək lazımdır.

## Yenidən yığmaq

```bash
brew install ffmpeg
scripts/build-app.sh   # proqram
scripts/make-dmg.sh    # yükləmə faylı: dist/RSV-Berpa-1.0.dmg
```

Testlər: `swift test`. Həqiqi faylla test üçün `RSV_TEST_DIR` (içində RSV və MP4 olan qovluq) və `RSV_TOOL` (untrunc faylı) dəyişənlərini verin.

## Quruluş

- `Sources/RSVCore`: kartın axtarışı, nümunənin seçilməsi, bərpa, yoxlama
- `Sources/RSVBerpa`: pəncərə
- `engine`: `untrunc` üçün sürətləndirmə düzəlişi və lisenziyası
- `scripts/build-app.sh`: `.app` faylını yığır
- `docs/ARXITEKTURA.md`: necə işlədiyi

Bərpanı [untrunc](https://github.com/anthwlock/untrunc) (GPL-2.0) edir. Proqramı başqalarına paylamazdan əvvəl onun və içindəki FFmpeg kitabxanalarının lisenziya şərtlərinə baxın.

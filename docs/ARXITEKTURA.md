# Arxitektura

Kart → `CardScanner` → `RSVFile` (başlıq yoxlanır) → `ReferenceFinder` → `RecoveryEngine` → `Verifier` → nəticə

- **ReferenceFinder**: sağlam klipin video ayarlarını (SPS) götürüb RSV-nin ilk 8 MB-ında axtarır. Tapılırsa, format eynidir. Yaxın nömrəli kliplər əvvəl yoxlanır.
- **RecoveryEngine**: `untrunc -rsv-ben` işlədir. Nəticə əvvəl gizli müvəqqəti fayla yazılır, yalnız uğurla bitəndə əsl adını alır.
- **Verifier**: 6 kadr çıxarır, sonra bütün videonu oxuyur. Son 1 saniyədəki zədə normal sayılır, çünki yazı orada kəsilib.
- **untrunc düzəlişi**: orijinal hər ~4 MB-lıq parça üçün 128 MB axtarırdı. Düzəliş axtarışı parçanın sonunda dayandırır və faylın metadata blokunda bitdiyi halda çökməni aradan qaldırır.

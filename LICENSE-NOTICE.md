# Lisensi & Atribusi

## 0. Status pemakaian proyek ini

Proyek ini dibuat dan digunakan untuk **keperluan pribadi, non-komersial**:
tidak dijual, tidak disewakan, tidak dijadikan produk/layanan berbayar, dan
tidak dibagikan sebagai produk kepada pihak lain.

Konsekuensi praktis:

- **NC** terpenuhi — pemakaian pribadi selalu diizinkan oleh lisensi.
- **BY** tetap dipatuhi — header atribusi LuxAlgo dipertahankan di dalam kode.
- **SA** belum aktif — kewajiban berbagi dengan lisensi sama hanya muncul bila
  kode ini **didistribusikan ulang**. Jika suatu saat dibagikan (gratis maupun
  tidak), hasilnya wajib tetap CC BY-NC-SA 4.0 dengan atribusi yang sama.

Jika status pemakaian berubah menjadi komersial, bagian turunan LuxAlgo harus
diganti/di-port ulang dari sumber berlisensi komersial.

## 1. Bagian yang berasal dari LuxAlgo

File berikut adalah **port (adaptasi) ke MQL5** dari indikator Pine Script v5:

> **Smart Money Concepts [LuxAlgo]** — © LuxAlgo
> Sumber: TradingView, script publik
> Lisensi asli: **Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0)**
> https://creativecommons.org/licenses/by-nc-sa/4.0/

File turunan:

| File | Isi turunan |
|---|---|
| `MQL5/Include/SMC/SMC_LuxAlgo.mqh` | Seluruh algoritma: leg, pivot swing/internal/equal, BOS/CHoCH, order block + filter volatilitas (ATR/CMR), mitigasi OB, FVG + auto threshold, EQH/EQL, trailing strong/weak high-low, premium/discount/equilibrium |
| `MQL5/Include/SMC/SMC_ChartDraw.mqh` | Tata letak visual (kotak OB internal/swing, FVG, label struktur, zona premium/discount) |
| `MQL5/Include/SMC/SMC_Strategy.mqh` | Pemakaian zona OB/FVG hasil port sebagai area entry |

### Kewajiban yang mengikat Anda

1. **BY — Atribusi.** Cantumkan "Smart Money Concepts [LuxAlgo] © LuxAlgo, CC BY-NC-SA 4.0" di setiap distribusi, termasuk file header (sudah dilakukan di kode) dan deskripsi produk.
2. **NC — Non-Komersial.** Kode turunan ini **tidak boleh** dijual, disewakan, dilanggankan, atau dipakai sebagai bagian layanan berbayar/sinyal berbayar.
3. **SA — ShareAlike.** Jika Anda memodifikasi dan mendistribusikan ulang, hasilnya wajib memakai lisensi **CC BY-NC-SA 4.0** yang sama, bukan lisensi tertutup.

## 2. Bagian yang merupakan karya asli proyek ini

Lapisan trading berikut **tidak** berasal dari LuxAlgo dan ditulis untuk proyek ini:

- `SMC_Risk.mqh` — position sizing, normalisasi lot, validasi margin & stop level
- `SMC_Trade.mqh` — eksekusi order, break-even, trailing ATR, partial close, expiry pending
- `SMC_Config.mqh` — orkestrasi parameter, filter sesi/spread, jam Jumat
- `SMC_Utils.mqh` — cache handle ATR, helper harga/point, deteksi bar baru
- `SMC_Alerts.mqh` — notifikasi popup/push/sound
- `ExperAdvisorSMC_V1.mq5` — loop multi-simbol, manajemen state, `OnTester`

Bagian tersebut tetap **terikat ShareAlike** selama didistribusikan bersama file turunan LuxAlgo di atas (satu karya gabungan).

## 3. Disclaimer

Perangkat lunak ini disediakan **apa adanya**, tanpa jaminan apa pun. Trading forex/crypto/komoditas memiliki risiko kehilangan modal. Uji di akun demo sebelum digunakan pada dana riil. Penulis tidak bertanggung jawab atas kerugian yang timbul dari penggunaan kode ini.

Kode ini bukan nasihat investasi dan bukan produk berbayar.

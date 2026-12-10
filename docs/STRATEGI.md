# Logika Strategi — Exper-Advisor-SMC-V1

Dokumen ini menjelaskan **algoritma** EA secara rinci, agar mudah diaudit dan dimodifikasi.

---

## 1. Deteksi Swing

Swing high terkonfirmasi bila:

- `high[i]` ≥ semua `high` pada `InpSwingLookback` bar **sebelum** dan **sesudah**-nya (bar lebih baru)
- Bar terbaru (belum tertutup) tidak pernah dipakai sebagai swing → menghindari repaint

```text
        ┌─ high[i] (swing)
   ─────┘ │ └─────
  lb bars │ lb bars  (kiri & kanan)
```

Swing low simetris dengan `low[i]`.

## 2. Klasifikasi Tren

Dengan urutan swing kronologis, dua swing high dan dua swing low terakhir dibandingkan:

| Pola | Tren |
|---|---|
| `HH` + `HL` | Bullish |
| `LH` + `LL` | Bearish |
| campuran | Ranging (`SMC_TREND_NONE`) |

Ambang: butuh selisih ≥ 2 sinyal dominan, mencegah flip-flop.

## 3. BOS vs CHoCH

Menggunakan **close** bar tertutup terakhir (`rates[1].close`):

| Kondisi | Event | Arah |
|---|---|---|
| `close > swing high terakhir`, tren sebelumnya bearish | **CHoCH** | Bullish |
| `close > swing high terakhir`, tren sebelumnya bullish | **BOS** | Bullish |
| `close < swing low terakhir`, tren sebelumnya bullish | **CHoCH** | Bearish |
| `close < swing low terakhir`, tren sebelumnya bearish | **BOS** | Bearish |

> Semantik ICT: CHoCH = break pertama melawan tren (indikasi reversal), BOS = break searah tren (kontinuasi).
> Jika `InpRequireChoch = true`, hanya CHoCH yang boleh menghasilkan trade (mode reversal-only).

## 4. Order Block

**Bullish OB (demand):** candle bearish `i` yang langsung diikuti displacement bullish `i-1`:

```text
syarat: close[i-1] - open[i-1] ≥ InpMinDisplacement × ATR
        close[i-1] > high[i]
zona  : [low[i], high[i]]     ← body/wick candle terakhir sebelum leg naik
```

**Bearish OB (supply):** cermin dari aturan di atas.

**Mitigasi:** OB dibuang jika setelah terbentuk ada bar yang menyentuh/masuk zona (`low ≤ ob.high` untuk demand). Semua OB tersisa = **unmitigated**.

## 5. Fair Value Gap

Tiga candle berurutan:

- **Bullish FVG:** `low[i-1] > high[i+1]` → gap `[high[i+1], low[i-1]]` (support)
- **Bearish FVG:** `high[i-1] < low[i+1]` → gap `[high[i-1], low[i+1]]` (resistance)

Filter ukuran: `gap ≥ 0.25 × InpMinDisplacement × ATR`. FVG yang sudah terisi (`filled`) tidak dipakai.

## 6. Konfluensi Likuiditas

Pool likuiditas = swing high/low yang berdekatan (`±8% ATR` dianggap *equal highs/lows*).

**Sweep** terdeteksi bila:

- `high[i] > level` **dan** `close[i] < level` → sweep high (stop hunt di atas, niat bearish)
- `low[i] < level` **dan** `close[i] > level` → sweep low (niat bullish)

Aturan veto:

| Arah rencana | Sweep terdeteksi | Hasil |
|---|---|---|
| BUY | sweep high | **batal** |
| SELL | sweep low | **batal** |
| BUY | sweep low | ✅ konfirmasi |
| SELL | sweep high | ✅ konfirmasi |

## 7. Penyusunan Trade Plan

```text
entry   = proximal edge zona        (BUY: top zona demand, SELL: bottom zona supply)
          → jika harga sudah melewati zona, pakai close[1]
buffer  = InpSlBufferAtr × ATR
SL      = zona low  − buffer   (BUY)
        = zona high + buffer   (SELL)
risk    = |entry − SL|                 (ditolak bila < 0.15 × ATR)
TP      = liquidity pool berikutnya    (TP_LIQUIDITY)
        = entry ± risk × InpTpRR       (TP_FIXED_RR)
RR      = |TP − entry| / risk          (ditolak bila < InpMinRR)
```

Setup `OB+FVG` dinilai paling kuat karena dua konsep SMC overlap pada level yang sama.

## 8. Position Sizing

```text
riskMoney  = equity × InpRiskPercent%
tickValue  = SYMBOL_TRADE_TICK_VALUE
tickSize   = SYMBOL_TRADE_TICK_SIZE
lossPerLot = (riskDistance / tickSize) × tickValue
lots       = riskMoney / lossPerLot
```

Lalu dinormalisasi: `MathFloor(lots / step) × step`, dibatasi `minLot`, `maxLot`, `InpMaxLot`, dan free margin (`OrderCalcMargin`).

## 9. Manajemen Posisi

| Aturan | Aksi |
|---|---|
| `rMultiple ≥ InpTrailStartR` & `InpBreakEvenAt1R` | SL → entry |
| `rMultiple ≥ InpTrailStartR` & `InpUseTrailing` | SL = price ∓ `InpTrailAtr × ATR` |
| CHoCH berlawanan & `InpCloseOnOppositeChoch` | Tutup posisi |
| Pending > `InpPendingExpiryHours` | Hapus order |

Break-even diberlakukan **sebelum** trailing agar SL tidak bergerak menjauh.

## 10. Filter Eksekusi

1. `InpAllowNewTrades` dan AutoTrading terminal aktif
2. Sesi London/New York (`InpUseSessions`)
3. Bukan Jumat jam ≥ 20:00 kecuali `InpTradeFridayLastHour`
4. Spread ≤ `InpMaxSpreadPoints`
5. Total posisi < `InpMaxOpenPositions`
6. Belum ada posisi di simbol tersebut
7. `InpOneTradePerSymbolDay` → belum ada deal hari ini
8. Stops memenuhi `SYMBOL_TRADE_STOPS_LEVEL`

## 11. Titik Audit / Pengembangan

| Area | Lokasi | Catatan |
|---|---|---|
| Ambang equal high/low | `SMC_LIQUIDITY_MQH` (`SMC_EQUAL_TOL_ATR`) | saat ini 0.08 |
| Mitigasi zona | `CSmcZones::BuildOrderBlocks` | bar berbasis close-only belum dipakai |
| Bias HTF | belum ada | roadmap V2 |
| Partial close | belum ada | roadmap V2 |

Semua fungsi deterministik per bar tertutup, sehingga **backtest dan live konsisten** (tidak ada repaint pada sinyal).

# Exper-Advisor-SMC-V1

Expert Advisor **MetaTrader 5 (MQL5)** berbasis **Smart Money Concepts (SMC)**.

Strategi menggabungkan empat konsep inti SMC:

| Konsep | Modul | Fungsi |
|---|---|---|
| Market structure | `SMC_Structure.mqh` | Swing detection, HH/HL vs LH/LL, **BOS** & **CHoCH** |
| Order Block | `SMC_Zones.mqh` | Candle terakhir sebelum displacement, filter mitigasi |
| Fair Value Gap | `SMC_Zones.mqh` | Imbalance 3-candle, filter gap minimum (ATR) |
| Liquidity | `SMC_Liquidity.mqh` | Equal high/low, **sweep** likuiditas, target TP berikutnya |

Semua sinyal harus lolos **confluence**: struktur → zona OB/FVG → sweep likuiditas → RR minimum → filter spread/sesi → manajemen risiko ATR.

---

## 1. Struktur Proyek

```
MQL5/
├── Experts/
│   └── ExperAdvisorSMC/
│       └── ExperAdvisorSMC_V1.mq5     ← EA utama (attach ke chart mana saja)
├── Include/
│   └── SMC/
│       ├── SMC_Types.mqh              ← enum & struct bersama
│       ├── SMC_Config.mqh             ← semua input parameter
│       ├── SMC_Utils.mqh              ← ATR (cached), point/pip, logging, new-bar
│       ├── SMC_Structure.mqh          ← swing, trend, BOS, CHoCH
│       ├── SMC_Zones.mqh              ← Order Block & FVG
│       ├── SMC_Liquidity.mqh          ← pool likuiditas, sweep, target
│       ├── SMC_Risk.mqh               ← lot sizing, validasi SL/TP
│       ├── SMC_Strategy.mqh           ← engine confluence → trade plan
│       ├── SMC_Trade.mqh              ← eksekusi, trailing, break-even
│       ├── SMC_Alerts.mqh             ← popup/push/sound
│       └── SMC_ChartDraw.mqh          ← gambar OB/FVG/swing di chart
└── Presets/
    ├── XAUUSD_M15.set
    ├── EURUSD_M15.set
    └── BTCUSD_H1.set
```

## 2. Instalasi

1. Buka MetaTrader 5 → **File ▸ Open Data Folder**.
2. Copy folder `MQL5/Experts/ExperAdvisorSMC` → `<Terminal Data>/MQL5/Experts/`.
3. Copy folder `MQL5/Include/SMC` → `<Terminal Data>/MQL5/Include/SMC/`.
4. Copy file `.set` dari `MQL5/Presets/` → `<Terminal Data>/MQL5/Presets/`.
5. Buka **MetaEditor** (F4), buka `ExperAdvisorSMC_V1.mq5`, tekan **F7** (Compile).
6. Kembali ke MT5, refresh Navigator, drag EA ke chart, centang **Allow Algo Trading**.

> Alternatif: simpan repo ini di dalam folder `MQL5` terminal sehingga path `Include/SMC/...` langsung valid.

## 3. Cara Kerja Sinyal

**Langkah evaluasi (per bar tertutup, per simbol):**

1. **Struktur** — deteksi swing (`InpSwingLookback` bar kiri/kanan), klasifikasi tren dari urutan HH/HL vs LH/LL.
2. **Event** — bar terakhir close menembus swing terakhir:
   - searah tren → **BOS** (kontinuasi)
   - melawan tren → **CHoCH** (potensi reversal)
   - jika `InpRequireChoch = true`, hanya CHoCH yang dipakai.
3. **Liquidity sweep** — cek wick yang menyapu high/low sebelumnya lalu close balik (stop hunt). Sweep berlawanan arah membatalkan setup.
4. **Zona entry** — OB demand/supply dan FVG bearish/bullish yang belum mitigated, berumur ≤ `InpMaxZoneAge`.
5. **Entry** — limit order di proximal edge zona. Bila OB dan FVG overlap → setup `OB+FVG` (paling kuat).
6. **Risk** — SL di luar batas zona + `InpSlBufferAtr × ATR`; TP di liquidity pool berikutnya (`TP_LIQUIDITY`) atau fixed `InpTpRR` (`TP_FIXED_RR`). Minimal `InpMinRR`.
7. **Eksekusi** — lot dari `InpRiskPercent` equity, dibatasi `InpMaxLot`, margin, dan `SYMBOL_VOLUME_STEP`.

**Manajemen posisi:** break-even di 1R, trailing ATR setelah `InpTrailStartR`, close otomatis saat CHoCH berlawanan, pending order kedaluwarsa setelah `InpPendingExpiryHours`.

## 4. Parameter Penting

| Parameter | Default | Keterangan |
|---|---|---|
| `InpSymbols` | `XAUUSD,EURUSD,BTCUSD` | Multi-simbol, pisahkan koma. Simbol tak dikenal broker otomatis di-skip |
| `InpSignalTF` | `PERIOD_M15` | Timeframe sinyal (M15/H1/H4) |
| `InpSwingLookback` | `5` | Sensitivitas swing (kecil = lebih banyak sinyal) |
| `InpRequireChoch` | `true` | `false` = BOS juga boleh entry |
| `InpMinDisplacement` | `1.2` | Kekuatan displacement pembentuk OB (× ATR) |
| `InpUseLiquiditySweep` | `true` | Wajibkan sweep likuiditas |
| `InpRiskPercent` | `1.0` | Risiko per trade (% equity) |
| `InpMinRR` | `2.0` | RR minimum yang diterima |
| `InpTpMode` | `TP_LIQUIDITY` | Target TP |
| `InpUseLimitOrders` | `true` | `false` = market entry |
| `InpMaxOpenPositions` | `3` | Batas posisi bersamaan (semua simbol) |
| `InpOneTradePerSymbolDay` | `true` | Batasi 1 trade/simbol/hari |
| `InpUseSessions` | `true` | London 07–11 & New York 12–16 (server time) |

> ⚠️ Jam sesi memakai **waktu server broker**. Sesuaikan `InpLondonStart` dll. jika server bukan GMT+2/+3.

## 5. Backtest (Strategy Tester)

1. **Ctrl+R** → pilih `ExperAdvisorSMC_V1`.
2. Simbol: **satu simbol per backtest** (mis. XAUUSD). Multi-simbol tidak didukung Mode "Every tick" standar.
3. Set `InpSymbols` = simbol yang diuji.
4. Model: **Every tick based on real ticks**, deposit min. $1.000, leverage sesuai broker.
5. Optimasi: `InpSwingLookback` (3–8), `InpMinDisplacement` (0.8–2.0), `InpSlBufferAtr` (0.2–0.8), `InpTpRR`.

`OnTester()` memberi skor `profit / relative DD`, dinormalisasi jumlah trade — hindari hasil dengan < 20 trade.

## 6. Catatan Risiko

- EA ini **belum di-backtest pada data broker Anda**. Selalu uji demo ≥ 1 bulan sebelum live.
- SMC bersifat subjektif; parameter hasil tuning satu pair belum tentu cocok untuk pair lain.
- Slippage/spread saat news bisa melewati SL. Gunakan `InpUseSpreadFilter` dan hindari akun dengan spread lebar.
- Tidak ada jaminan profit. Gunakan risiko ≤ 1% per trade.

## 7. Roadmap V2

- [ ] Multi-timeframe bias (HTF H4/D1 dikonfirmasi LTF M15)
- [ ] News filter otomatis (calendar MQL5)
- [ ] Partial close di 1R / 2R
- [ ] Panel dashboard on-chart (status per simbol)
- [ ] Unit test logika struktur dengan data CSV

---

Lisensi: gunakan sesuai kebutuhan pribadi. Dikembangkan di branch `arena/597b81a4-exper-advisor-smc-v1`.

# Exper-Advisor-SMC-V1

Expert Advisor **MetaTrader 5 (MQL5)** dengan inti strategi berupa **port langsung indikator Pine Script "Smart Money Concepts [LuxAlgo]"** ke MQL5, ditambah lapisan eksekusi trading (risiko, filter, multi-simbol, alert).

> ⚠️ **Lisensi**: inti SMC adalah port dari © LuxAlgo, **CC BY-NC-SA 4.0** → wajib atribusi, **tidak untuk penggunaan komersial**, dan distribusi ulang harus memakai lisensi sama. Baca [`LICENSE-NOTICE.md`](LICENSE-NOTICE.md).

---

## 1. Yang di-port dari Pine (bukan versi "mirip")

| Fitur Pine | Baris logika asli | Implementasi MQL5 |
|---|---|---|
| `leg(size)` | `ta.highest/lowest(size)` vs high/low bar | `CSmcLuxAlgo::LegAt` |
| `startOfNewLeg/Bullish/BearishLeg` | `ta.change(leg)` | pembandingan leg antar bar |
| `pivot` UDT + `getCurrentStructure()` | update `currentLevel/lastLevel/crossed/barTime` | `UpdatePivots()` |
| `displayStructure()` | `ta.crossover/crossunder(close, pivot)` + `crossed` flag | `DetectBreaks()` |
| BOS vs CHoCH | `t_rend.bias == BEARISH ? CHOCH : BOS` | field `isChoch` pada `LuxEvent` |
| `highVolatilityBar` + `parsedHigh/Low` | `(high-low) >= 2*volatility` → swap OHLC | array `m_parsedHigh/Low` |
| `orderBlockFilter` | ATR(200) atau `ta.cum(ta.tr)/bar_index` | `InpLuxObFilter` |
| `storeOrdeBlock()` | `slice(pivot.barIndex, bar_index)` → `indexof(max/min)` | `StoreOrderBlock()` |
| `deleteOrderBlocks()` | mitigasi via `close` atau `high/low` | `MitigateOrderBlocks()` |
| `drawFairValueGaps()` | `currentLow > last2High` + `barDeltaPercent > threshold` | blok FVG pada `Refresh()` |
| `fairValueGapsThreshold` | `ta.cum(abs(delta%))/bar_index*2` | `m_cumDelta / m_barCount * 2` |
| `deleteFairValueGaps()` | `low < bottom` / `high > top` | `MitigateFvgs()` |
| `trailingExtremes` | `Strong/Weak High/Low` | `m_trailing` + `StrongHigh()/StrongLow()` |
| Premium/Discount | `0.95/0.05` och `math.avg` | `PremiumTop()/DiscountBottom()/Equilibrium()` |
| Equal High/Low | `abs(level-low[size]) < threshold*atr` | deteksi di `UpdatePivots()` |
| Confluence filter | `high-max(close,open) > min(close,open)-low` | `InpLuxConfluenceFilter` |
| Internal vs Swing | dua instance struktur (`len=5` dan `len=50`) | `m_internal` dan `m_swing` |

**Urutan eksekusi per bar juga sama dengan Pine:** `getCurrentStructure()` → `displayStructure()` → `deleteFairValueGaps()` → `deleteOrderBlocks()` → `drawFairValueGaps()`.

Yang **tidak** di-port (karena bukan inti sinyal): `plotcandle`, MTF levels (Daily/Weekly/Monthly), `alertcondition`, dan `xloc.bar_index` label positioning.

## 2. Lapisan trading (karya proyek ini, bukan dari LuxAlgo)

- **Entry**: sinyal swing `CHoCH`/`BOS` → zona entry = Swing/Internal **Order Block** (fallback **FVG**) → filter **premium/discount**.
- **Risiko**: lot dari `InpRiskPercent`, cap `InpMaxLot`, cek step/min/max & margin, SL di luar zona + buffer ATR.
- **TP**: `TP_LIQUIDITY` (strong high/low atau equilibrium) atau `TP_FIXED_RR`.
- **Manajemen**: partial close di 1R, break-even 1R, trailing ATR, close saat CHoCH berlawanan, expiry pending order.
- **Filter**: sesi London/NY, Jumat sore, spread, max posisi, 1 trade/simbol/hari.
- **Multi-simbol**: satu EA di satu chart, memproses daftar simbol.

## 3. Struktur Proyek

```
MQL5/
├── Experts/ExperAdvisorSMC/ExperAdvisorSMC_V1.mq5   ← EA utama
├── Include/SMC/
│   ├── SMC_LuxAlgo.mqh      ★ port engine SMC (LuxAlgo)
│   ├── SMC_ChartDraw.mqh    ★ visual ala LuxAlgo
│   ├── SMC_Strategy.mqh     ★ sinyal trading dari zona port
│   ├── SMC_Risk.mqh           sizing & validasi stop
│   ├── SMC_Trade.mqh          eksekusi & manajemen posisi
│   ├── SMC_Config.mqh         semua input parameter
│   ├── SMC_Utils.mqh          helper (ATR cache, point, new bar)
│   ├── SMC_Alerts.mqh         alert popup/push/sound
│   └── SMC_Types.mqh          enum & struct bersama
└── Presets/  XAUUSD_M15.set · EURUSD_M15.set · BTCUSD_H1.set
```

★ = memuat kode turunan LuxAlgo (CC BY-NC-SA 4.0).

## 4. Instalasi

1. MT5 → **File ▸ Open Data Folder**.
2. Copy `MQL5/Experts/ExperAdvisorSMC` → `<Data>/MQL5/Experts/`.
3. Copy `MQL5/Include/SMC` → `<Data>/MQL5/Include/SMC/`.
4. Copy `MQL5/Presets/*.set` → `<Data>/MQL5/Presets/`.
5. MetaEditor (F4) → buka `ExperAdvisorSMC_V1.mq5` → **F7** compile.
6. Di MT5: drag EA ke chart, centang **Allow Algo Trading**, load preset.

## 5. Setelan Awal yang Disarankan

| Parameter | XAUUSD M15 | EURUSD M15 | BTCUSD H1 |
|---|---|---|---|
| `InpLuxSwingLength` | 50 | 50 | 50 |
| `InpLuxInternalLength` | 5 | 5 | 5 |
| `InpRequireChoch` | true | true | true |
| `InpUsePremiumDiscount` | true | true | true |
| `InpRiskPercent` | 0.75 | 1.0 | 0.5 |
| `InpMinRR` | 2.0 | 2.0 | 2.5 |
| `InpSlBufferAtr` | 0.45 | 0.35 | 0.6 |
| `InpMaxSpreadPoints` | 45 | 20 | 200 |

Cocokkan dengan indikator LuxAlgo di TradingView: set **swingsLength = 50**, **internal = 5**, **Equal HL bars = 3**, **threshold = 0.1**, **OB filter = Atr**, **Mitigation = High/Low**. Bila label BOS/CHoCH di MT5 dan TradingView berbeda, biasanya karena **timezone/close bar** atau broker punya bar historis berbeda — cek di TF M15 dengan data ≥ 1500 bar.

## 6. Backtest

1. **Ctrl+R** → pilih `ExperAdvisorSMC_V1`, satu simbol per run.
2. `InpSymbols` = simbol yang diuji, `InpSignalTF` = timeframe uji.
3. Model **Every tick based on real ticks**, deposit ≥ $1.000.
4. Optimasi: `InpLuxSwingLength` (20–80), `InpLuxInternalLength` (3–10), `InpSlBufferAtr` (0.2–0.8), `InpMinRR` (1.5–3.0).
5. `OnTester()` = `profit / relative DD` dengan penalti bila trade < 20.

## 7. Catatan & Batasan

- `InpLuxScanBars = 1500` berarti setiap refresh memproses 1500 bar. Di M15 itu ~15 hari; naikkan bila ingin zona lebih tua, tapi biaya CPU naik.
- FVG LuxAlgo asli mendukung **timeframe berbeda**; port ini memakai timeframe chart/`InpSignalTF` saja.
- Mitigasi OB memakai close/high/low bar berjalan (sama seperti Pine), sehingga OB bisa hilang di bar yang sama saat harga menembusnya.
- EA tidak menggambar ulang candle berwarna (`plotcandle` tidak di-port).

## 8. Roadmap

- [x] Port struktur + OB + FVG + EQH/EQL + premium/discount
- [x] Visual chart ala LuxAlgo
- [ ] MTF levels (Daily/Weekly/Monthly) seperti Pine
- [ ] Panel dashboard multi-simbol
- [ ] News filter otomatis

---

Dikembangkan di branch `arena/597b81a4-exper-advisor-smc-v1`.

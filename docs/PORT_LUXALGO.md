# Catatan Port: Pine Script → MQL5

Dokumen ini memetakan **setiap bagian** indikator Pine "Smart Money Concepts [LuxAlgo]" ke kode MQL5, termasuk perbedaan semantik yang tidak bisa dihilangkan.

---

## 1. Konvensi Indeks

| Konsep | Pine | MQL5 |
|---|---|---|
| Indeks bar | `bar_index` (naik ke kanan) | `i` = series index (0 = bar terbaru), `k` = indeks absolut (0 = bar tertua di window) |
| `high[size]` | `size` bar ke belakang | `rates[i + size].high` |
| `ta.highest(size)` | max `high` dari `bar_index-size` s/d `bar_index-1` | loop `j = k-len .. k-1` pada array absolut |
| Array slice | `arr.slice(a, b)` | loop eksplisit `for(j = a; j < b; j++)` |

`k = total - 1 - i`, sehingga `rates[i + size]` setara `k - len` saat pivot dideteksi.

## 2. Leg & Pivot

**Pine**
```pine
leg(size) =>
    newLegHigh = high[size] > ta.highest(size)
    newLegLow  = low[size]  < ta.lowest(size)
    newLegHigh ? BEARISH_LEG : newLegLow ? BULLISH_LEG : leg[1]
```

**MQL5** `CSmcLuxAlgo::LegAt()`

- Menggunakan **raw** high/low (bukan parsed), sama seperti Pine.
- Mengembalikan `-1` bila tidak ada leg baru → dipetakan ke `ta.change(leg) == 0`.

**Penting:** Pine menyimpan `leg` sebagai `var` (persisten). Port mengembalikan `-1` agar pemanggil mempertahankan leg terakhir di `LuxStructState::leg`. Ini identik secara perilaku.

## 3. Update Pivot (`getCurrentStructure`)

**Pine** `p_ivot.currentLevel := low[size]` dst, hanya saat `startOfNewLeg`.
**MQL5** `UpdatePivots()` — dipanggil tiap bar untuk tiga instance:

| Instance | `len` | Sumber input |
|---|---|---|
| `m_equal` | `InpLuxEqualLength` (3) | hanya deteksi EQH/EQL |
| `m_swing` | `InpLuxSwingLength` (50) | struktur utama + trailing strong/weak |
| `m_internal` | `InpLuxInternalLength` (5) | struktur internal |

Urutan pemanggilan sama dengan Pine: equal → swing → internal.

## 4. Deteksi BOS/CHoCH (`displayStructure`)

**Pine**
```pine
if ta.crossover(close, p_ivot.currentLevel) and not p_ivot.crossed and extraCondition
    tag = t_rend.bias == BEARISH ? CHOCH : BOS
    p_ivot.crossed := true
    t_rend.bias := BULLISH
    storeOrdeBlock(p_ivot, internal, BULLISH)
```

**MQL5** `DetectBreaks()`

```mql5
closeNow  > lowPivot.currentLevel &&
closePrev <= lowPivot.currentLevel &&
!lowPivot.crossed && extraBull
```

- `ta.crossover(close, level)` ≡ `closeNow > level && closePrev <= level` (Pine menggunakan `close[1]`).
- `extraCondition` internal: `internal pivot level != swing pivot level && bullishBar`. Port memakai `m_internal.lowPivot.currentLevel != m_swing.lowPivot.currentLevel` **plus** filter confluence bila aktif — sama seperti Pine (Pine mengabaikan filter bila `internalFilterConfluenceInput = false`, sehingga `bullishBar = true`).
- Status tren disimpan per instance (`st.trend.bias`), sehingga CHoCH internal dan swing bisa berbeda arah — persis seperti Pine.

**Catatan implementasi:** pada versi pertama port, deteksi break hanya dijalankan pada bar tempat pivot baru terbentuk. Itu salah: Pine memanggil `displayStructure()` di **setiap** bar. Sudah diperbaiki — `DetectBreaks()` kini dipanggil tiap bar untuk swing dan internal.

## 5. Order Block

**Pine**
```pine
storeOrdeBlock(p_ivot, internal, bias) =>
    a_rray := parsedHighs.slice(p_ivot.barIndex, bar_index)
    parsedIndex := p_ivot.barIndex + a_rray.indexof(a_rray.max())
    orderBlock.new(parsedHighs[parsedIndex], parsedLows[parsedIndex], times[parsedIndex], bias)
```

**MQL5** `StoreOrderBlock()`

- Mencari **bar parsed** dengan high tertinggi (OB bearish) atau low terendah (OB bullish) antara indeks pivot dan bar penembus.
- `barHigh = m_parsedHigh[bestK]`, `barLow = m_parsedLow[bestK]` — identik.
- Penyimpanan `unshift` + batas `LUX_MAX_OB = 100` (Pine: `if orderBlocks.size() >= 100 pop()`).
- Nomor OB paling baru selalu indeks `0`.

## 6. Mitigasi

| Pine | MQL5 |
|---|---|
| `bearishOrderBlockMitigationSource = CLOSE ? close : high` | `srcBear = m_curClose` atau `m_curHigh` |
| `bullishOrderBlockMitigationSource = CLOSE ? close : low` | `srcBull = m_curClose` atau `m_curLow` |
| OB dihapus bila `srcBear > ob.barHigh` (bearish) | `MitigateOrderBlocks()` |
| `alerts.swingBearishOrderBlock := true` | `m_alerts.swingBearishOrderBlock = true` |

**Perbedaan halus:** Pine menghapus elemen array saat iterasi, sedangkan port beriterasi dari indeks terakhir ke 0 lalu menggeser elemen. Hasil akhirnya sama; alert tetap di-set bila ada OB yang termitigasi di bar itu.

## 7. Fair Value Gap

**Pine (disederhanakan ke chart timeframe)**
```pine
barDeltaPercent = (lastClose - lastOpen) / (lastOpen * 100)
threshold = auto ? ta.cum(abs(barDeltaPercent))/bar_index*2 : 0
bullishFVG = currentLow > last2High and lastClose > last2High and barDeltaPercent > threshold
```

**MQL5** blok FVG di `Refresh()`

- `lastClose = rates[i+1].close`, `lastOpen = rates[i+1].open`, `last2High = rates[i+2].high` — sama dengan `[close[1], open[1], high[2], low[2]]`.
- `m_cumDelta += |barDeltaPercent|`, `threshold = m_cumDelta / m_barCount * 2`.
- Mitigasi: `low < bottom` (bullish) / `high > top` (bearish) — memakai **bar berjalan**.

## 8. Strong / Weak High & Low

**Pine** `updateTrailingExtremes()` memperbarui `trailing.top/bottom` tiap bar; label = `Strong High` bila tren bearish, `Weak High` bila bullish.

**MQL5** `m_trailing.top/bottom` diperbarui dalam loop; `StrongHigh()`/`StrongLow()` dipakai sebagai target TP `TP_LIQUIDITY`.

## 9. Premium / Discount

**Pine**
```pine
drawZone(..., 0.95*top + 0.05*bottom, ..., 'Premium', ...)
equilibriumLevel = math.avg(top, bottom)
drawZone(..., 0.525*top + 0.475*bottom, 0.525*bottom + 0.475*top, 'Equilibrium', ...)
drawZone(..., 0.95*bottom + 0.05*top, ..., 'Discount', ...)
```

**MQL5** `m_premiumLevel`, `m_equilibrium`, `m_discountLevel` dihitung di akhir `Refresh()`, dipakai untuk filter arah entry (`InpUsePremiumDiscount`).

## 10. Perbedaan yang Disengaja

| Item | Pine | Port MQL5 | Alasan |
|---|---|---|---|
| MTF levels (D/W/M) | `request.security` | tidak ada | tidak dipakai untuk entry; bisa ditambah V2 |
| `plotcandle` warna tren | ada | tidak ada | visual opsional, tidak memengaruhi sinyal |
| Mode HISTORICAL vs PRESENT | hapus objek lama | pola selalu "PRESENT" | MQL5 menggambar ulang per bar |
| FVG timeframe terpisah | `fairValueGapsTimeframe` | selalu timeframe sinyal | menghindari `request.security` berlapis |
| `alertcondition()` | 16 alert | notifikasi langsung saat entry/fill | disesuaikan dengan kebutuhan EA |

## 11. Cara Verifikasi Cepat

1. Buka chart M15 XAUUSD di MT5, attach EA dengan `InpDrawStructure=true`, `InpDrawZones=true`.
2. Di TradingView, chart simbol & TF sama, set indikator LuxAlgo: swingsLength 50, internal 5, EQ bars 3, threshold 0.1.
3. Bandingkan **garis BOS/CHoCH terakhir** (waktu & level). Beda ±1 bar biasanya karena perbedaan zona waktu server/tutup bar.
4. Bandingkan OB swing terbaru: kotak harus berada di candle yang sama.
5. FVG: aktifkan `InpLuxUseFvg`; kotak putus-putus harus cocok dengan FVG LuxAlgo terakhir.

Jika terdapat perbedaan sistematis, kirimkan screenshot kedua chart pada bar yang sama — modul `UpdatePivots/DetectBreaks` adalah tempat pertama yang perlu dicek.

//+------------------------------------------------------------------+
//|                                                 SMC_LuxAlgo.mqh  |
//|                                                                  |
//|  MQL5 port of "Smart Money Concepts [LuxAlgo]"                    |
//|  Original Pine Script v5 (c) LuxAlgo                              |
//|  Licensed under CC BY-NC-SA 4.0                                   |
//|  https://creativecommons.org/licenses/by-nc-sa/4.0/               |
//|                                                                  |
//|  This file is an adaptation (port) of that Pine script. It keeps  |
//|  the original algorithm intact: legs, swing pivots, BOS/CHoCH,    |
//|  order blocks with ATR/CMR volatility filter, mitigation,         |
//|  fair value gaps, equal highs/lows, trailing strong/weak levels   |
//|  and premium/discount equilibrium.                                |
//|                                                                  |
//|  SA: redistribution must keep this license and attribution.       |
//|  NC: no commercial use of this port.                              |
//+------------------------------------------------------------------+
#property copyright "Port of Smart Money Concepts [LuxAlgo] (c) LuxAlgo, CC BY-NC-SA 4.0"

#ifndef __SMC_LUXALGO_MQH__
#define __SMC_LUXALGO_MQH__

#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Utils.mqh>

//--- port of the Pine constants ------------------------------------
#define LUX_BULLISH_LEG    1
#define LUX_BEARISH_LEG    0
#define LUX_BULLISH       +1
#define LUX_BEARISH       -1
#define LUX_MAX_OB         100      // Pine: orderBlocks.size() >= 100 -> pop()
#define LUX_MAX_STRUCT     400      // kept structure events for freshness checks

//+------------------------------------------------------------------+
//| Pine `pivot`                                                     |
//+------------------------------------------------------------------+
struct LuxPivot
  {
   double   currentLevel;
   double   lastLevel;
   bool     crossed;
   datetime barTime;
   int      barK;          // absolute bar index (oldest = 0)

   void Reset()
     {
      currentLevel = 0.0;
      lastLevel    = 0.0;
      crossed      = false;
      barTime      = 0;
      barK         = -1;
     }
  };

//+------------------------------------------------------------------+
//| Pine `trend`                                                     |
//+------------------------------------------------------------------+
struct LuxTrend
  {
   int bias;
  };

//+------------------------------------------------------------------+
//| Pine `orderBlock`                                                |
//+------------------------------------------------------------------+
struct LuxOrderBlock
  {
   double   barHigh;
   double   barLow;
   datetime barTime;
   int      bias;          // LUX_BULLISH / LUX_BEARISH
   int      barK;
  };

//+------------------------------------------------------------------+
//| Pine `fairValueGap`                                              |
//+------------------------------------------------------------------+
struct LuxFvg
  {
   double   top;
   double   bottom;
   int      bias;
   datetime time;
   int      barK;
  };

//+------------------------------------------------------------------+
//| Pine `alerts`                                                    |
//+------------------------------------------------------------------+
struct LuxAlerts
  {
   bool internalBullishBOS;
   bool internalBearishBOS;
   bool internalBullishCHoCH;
   bool internalBearishCHoCH;
   bool swingBullishBOS;
   bool swingBearishBOS;
   bool swingBullishCHoCH;
   bool swingBearishCHoCH;
   bool internalBullishOrderBlock;
   bool internalBearishOrderBlock;
   bool swingBullishOrderBlock;
   bool swingBearishOrderBlock;
   bool equalHighs;
   bool equalLows;
   bool bullishFairValueGap;
   bool bearishFairValueGap;

   void Reset()
     {
      internalBullishBOS = false;  internalBearishBOS = false;
      internalBullishCHoCH = false; internalBearishCHoCH = false;
      swingBullishBOS = false;     swingBearishBOS = false;
      swingBullishCHoCH = false;   swingBearishCHoCH = false;
      internalBullishOrderBlock = false; internalBearishOrderBlock = false;
      swingBullishOrderBlock = false;    swingBearishOrderBlock = false;
      equalHighs = false;          equalLows = false;
      bullishFairValueGap = false; bearishFairValueGap = false;
     }
  };

//+------------------------------------------------------------------+
//| Pine `trailingExtremes`                                          |
//+------------------------------------------------------------------+
struct LuxTrailing
  {
   double   top;
   double   bottom;
   datetime lastTopTime;
   datetime lastBottomTime;
   int      barK;
  };

//+------------------------------------------------------------------+
//| Structure event (BOS / CHoCH) produced by the port               |
//+------------------------------------------------------------------+
struct LuxEvent
  {
   datetime   time;
   double     level;
   int        bias;        // direction of the break
   bool       isChoch;
   bool       internal;
   int        barK;
  };

//+------------------------------------------------------------------+
//| Per-instance structural state (swing / internal / equal)         |
//+------------------------------------------------------------------+
struct LuxStructState
  {
   int        len;
   int        leg;
   int        prevLeg;
   bool       legInitialised;
   LuxPivot   highPivot;
   LuxPivot   lowPivot;
   LuxTrend   trend;

   void Reset()
     {
      leg            = 0;
      prevLeg        = 0;
      legInitialised = false;
      highPivot.Reset();
      lowPivot.Reset();
      trend.bias     = 0;
     }
  };

//+------------------------------------------------------------------+
//| Main engine                                                      |
//+------------------------------------------------------------------+
class CSmcLuxAlgo
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_tf;
   int               m_bars;

   // per bar series (index k: 0 = oldest bar of the scanned window)
   double            m_parsedHigh[];
   double            m_parsedLow[];
   double            m_rawHigh[];
   double            m_rawLow[];
   datetime          m_times[];

   LuxStructState    m_swing;
   LuxStructState    m_internal;
   LuxStructState    m_equal;

   LuxOrderBlock     m_swingOb[];
   LuxOrderBlock     m_internalOb[];
   LuxFvg            m_fvgs[];
   int               m_swingObCount;
   int               m_internalObCount;
   int               m_fvgCount;

   LuxEvent          m_events[];
   int               m_eventCount;

   LuxTrailing       m_trailing;
   LuxAlerts         m_alerts;
   double            m_atr200;
   double            m_equilibrium;
   double            m_premiumLevel;
   double            m_discountLevel;

   // FVG cumulative threshold state (Pine: ta.cum(|delta%|)/bar_index*2)
   double            m_cumDelta;
   int               m_barCount;

   bool              m_ready;
   int               m_lastK;
   double            m_curHigh;    // raw high of the bar being processed
   double            m_curLow;     // raw low
   double            m_curClose;   // close

   //-------------- helpers -----------------------------------------
   int               LegAt(const int k, const int len, const double &h[], const double &l[],
                          const double &ph[], const double &pl[]);
   void              PushEvent(const LuxEvent &e);
   void              StoreOrderBlock(const bool internal, const int bias,
                                     const int pivotK, const int currentK);
   void              MitigateOrderBlocks(void);
   void              MitigateFvgs(void);
   void              UpdatePivots(LuxStructState &st, const int k, const int i,
                                  const bool internal, const bool equal,
                                  const MqlRates &rates[]);
   void              DetectBreaks(LuxStructState &st, const int k, const int i,
                                  const bool internal, const MqlRates &rates[]);

public:
                     CSmcLuxAlgo(void);
                    ~CSmcLuxAlgo(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf, const int bars);
   bool              Refresh(void);

   //--- state accessors (as the Pine script exposes them) ---------
   int               SwingTrend(void)    const { return m_swing.trend.bias; }
   int               InternalTrend(void) const { return m_internal.trend.bias; }
   double            AtrMeasure(void)    const { return m_atr200; }

   double            SwingHighLevel(void) const { return m_swing.highPivot.currentLevel; }
   double            SwingLowLevel(void)  const { return m_swing.lowPivot.currentLevel; }
   double            StrongHigh(void)     const { return m_trailing.top; }
   double            StrongLow(void)      const { return m_trailing.bottom; }
   double            Equilibrium(void)    const { return m_equilibrium; }
   double            PremiumTop(void)     const { return m_premiumLevel; }
   double            DiscountBottom(void) const { return m_discountLevel; }

   bool              LastEvent(LuxEvent &out, const bool internal) const;
   bool              EventFresh(const LuxEvent &e, const int maxBars) const;

   bool              NearestOrderBlock(const int bias, const double refPrice,
                                       LuxOrderBlock &out, bool internal = false) const;
   bool              NearestFvg(const int bias, const double refPrice, LuxFvg &out) const;

   int               SwingObCount(void)    const { return m_swingObCount; }
   int               InternalObCount(void) const { return m_internalObCount; }
   int               FvgCount(void)        const { return m_fvgCount; }

   bool              GetSwingOrderBlocks(LuxOrderBlock &out[]) const;
   bool              GetInternalOrderBlocks(LuxOrderBlock &out[]) const;
   bool              GetFvgs(LuxFvg &out[]) const;

   bool              IsInDiscount(const double price) const
     { return (m_equilibrium > 0.0 && price < m_equilibrium); }
   bool              IsInPremium(const double price) const
     { return (m_equilibrium > 0.0 && price > m_equilibrium); }

   LuxAlerts         Alerts(void) const { return m_alerts; }
   bool              Ready(void)  const { return m_ready; }
  };

//+------------------------------------------------------------------+
CSmcLuxAlgo::CSmcLuxAlgo(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_bars(1500),
   m_swingObCount(0),
   m_internalObCount(0),
   m_fvgCount(0),
   m_eventCount(0),
   m_atr200(0.0),
   m_equilibrium(0.0),
   m_premiumLevel(0.0),
   m_discountLevel(0.0),
   m_cumDelta(0.0),
   m_barCount(0),
   m_ready(false),
   m_lastK(0),
   m_curHigh(0.0),
   m_curLow(0.0),
   m_curClose(0.0)
  {
   m_swing.Reset();
   m_internal.Reset();
   m_equal.Reset();
   m_trailing.top = 0.0;
   m_trailing.bottom = 0.0;
   m_trailing.barK = 0;
   m_alerts.Reset();
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::Init(const string symbol, const ENUM_TIMEFRAMES tf, const int bars)
  {
   m_symbol = symbol;
   m_tf     = tf;
   m_bars   = MathMax(300, bars);

   m_swing.len    = MathMax(2, InpLuxSwingLength);
   m_internal.len = MathMax(2, InpLuxInternalLength);
   m_equal.len    = MathMax(1, InpLuxEqualLength);

   m_swing.Reset();
   m_internal.Reset();
   m_equal.Reset();

   return (m_symbol != "" && m_tf != PERIOD_CURRENT);
  }

//+------------------------------------------------------------------+
//| Pine `leg(size)`                                                 |
//| 0 = bearish leg (new high made), 1 = bullish leg (new low made)  |
//+------------------------------------------------------------------+
int CSmcLuxAlgo::LegAt(const int k, const int len, const double &h[], const double &l[],
                       const double &ph[], const double &pl[])
  {
   if(k < len)
      return -1;      // not enough history yet

   double highest = -DBL_MAX;
   double lowest  = DBL_MAX;

   for(int j = k - len; j < k; j++)   // Pine: ta.highest(size) = bars k-size .. k-1
     {
      if(h[j] > highest) highest = h[j];
      if(l[j] < lowest)  lowest  = l[j];
     }

   bool newLegHigh = (h[k] > highest);
   bool newLegLow  = (l[k] < lowest);

   if(newLegHigh)
      return LUX_BEARISH_LEG;
   if(newLegLow)
      return LUX_BULLISH_LEG;

   return -1;   // unchanged
  }

//+------------------------------------------------------------------+
void CSmcLuxAlgo::PushEvent(const LuxEvent &e)
  {
   int n = m_eventCount;
   ArrayResize(m_events, n + 1);
   m_events[n] = e;
   m_eventCount++;

   if(m_eventCount > LUX_MAX_STRUCT)
     {
      // drop the oldest half to keep the array bounded
      int drop = m_eventCount / 2;
      for(int i = 0; i < m_eventCount - drop; i++)
         m_events[i] = m_events[i + drop];
      m_eventCount -= drop;
      ArrayResize(m_events, m_eventCount);
     }
  }

//+------------------------------------------------------------------+
//| Pine `storeOrdeBlock()`                                          |
//| Locate the extreme parsed bar between the broken pivot and now,  |
//| then register it as an order block.                              |
//+------------------------------------------------------------------+
void CSmcLuxAlgo::StoreOrderBlock(const bool internal, const int bias,
                                  const int pivotK, const int currentK)
  {
   if(pivotK < 0 || pivotK >= currentK)
      return;

   int    bestK = -1;
   double best  = (bias == LUX_BEARISH ? -DBL_MAX : DBL_MAX);

   for(int j = pivotK; j < currentK && j < ArraySize(m_parsedHigh); j++)
     {
      double v = (bias == LUX_BEARISH ? m_parsedHigh[j] : m_parsedLow[j]);
      if(bias == LUX_BEARISH)
        {
         if(v > best) { best = v; bestK = j; }
        }
      else
        {
         if(v < best) { best = v; bestK = j; }
        }
     }

   if(bestK < 0)
      return;

   LuxOrderBlock ob;
   ob.barHigh = m_parsedHigh[bestK];
   ob.barLow  = m_parsedLow[bestK];
   ob.barTime = m_times[bestK];
   ob.bias    = bias;
   ob.barK    = bestK;

   if(internal)
     {
      // unshift
      ArrayResize(m_internalOb, m_internalObCount + 1);
      for(int i = m_internalObCount; i > 0; i--)
         m_internalOb[i] = m_internalOb[i - 1];
      m_internalOb[0] = ob;
      m_internalObCount++;
      if(m_internalObCount > LUX_MAX_OB)
        {
         m_internalObCount = LUX_MAX_OB;
         ArrayResize(m_internalOb, m_internalObCount);
        }
     }
   else
     {
      ArrayResize(m_swingOb, m_swingObCount + 1);
      for(int i = m_swingObCount; i > 0; i--)
         m_swingOb[i] = m_swingOb[i - 1];
      m_swingOb[0] = ob;
      m_swingObCount++;
      if(m_swingObCount > LUX_MAX_OB)
        {
         m_swingObCount = LUX_MAX_OB;
         ArrayResize(m_swingOb, m_swingObCount);
        }
     }
  }

//+------------------------------------------------------------------+
//| Remove mitigated order blocks (Pine: deleteOrderBlocks)          |
//+------------------------------------------------------------------+
void CSmcLuxAlgo::MitigateOrderBlocks(void)
  {
   if(m_curClose <= 0.0)
      return;

   // Pine: bearishOrderBlockMitigationSource / bullishOrderBlockMitigationSource
   double srcBear = (InpLuxMitigation == LUX_MITIGATION_CLOSE ? m_curClose : m_curHigh);
   double srcBull = (InpLuxMitigation == LUX_MITIGATION_CLOSE ? m_curClose : m_curLow);

   //--- internal order blocks
   for(int i = m_internalObCount - 1; i >= 0; i--)
     {
      bool crossed = false;
      if(m_internalOb[i].bias == LUX_BEARISH && srcBear > m_internalOb[i].barHigh)
        {
         crossed = true;
         m_alerts.internalBearishOrderBlock = true;
        }
      else if(m_internalOb[i].bias == LUX_BULLISH && srcBull < m_internalOb[i].barLow)
        {
         crossed = true;
         m_alerts.internalBullishOrderBlock = true;
        }

      if(crossed)
        {
         for(int j = i; j < m_internalObCount - 1; j++)
            m_internalOb[j] = m_internalOb[j + 1];
         m_internalObCount--;
         ArrayResize(m_internalOb, m_internalObCount);
        }
     }

   //--- swing order blocks
   for(int i = m_swingObCount - 1; i >= 0; i--)
     {
      bool crossed = false;
      if(m_swingOb[i].bias == LUX_BEARISH && srcBear > m_swingOb[i].barHigh)
        {
         crossed = true;
         m_alerts.swingBearishOrderBlock = true;
        }
      else if(m_swingOb[i].bias == LUX_BULLISH && srcBull < m_swingOb[i].barLow)
        {
         crossed = true;
         m_alerts.swingBullishOrderBlock = true;
        }

      if(crossed)
        {
         for(int j = i; j < m_swingObCount - 1; j++)
            m_swingOb[j] = m_swingOb[j + 1];
         m_swingObCount--;
         ArrayResize(m_swingOb, m_swingObCount);
        }
     }
  }

//+------------------------------------------------------------------+
//| Remove filled fair value gaps (Pine: deleteFairValueGaps)        |
//+------------------------------------------------------------------+
void CSmcLuxAlgo::MitigateFvgs(void)
  {
   if(m_curClose <= 0.0)
      return;

   for(int i = m_fvgCount - 1; i >= 0; i--)
     {
      bool filled = false;
      if(m_fvgs[i].bias == LUX_BULLISH && m_curLow < m_fvgs[i].bottom)
         filled = true;
      if(m_fvgs[i].bias == LUX_BEARISH && m_curHigh > m_fvgs[i].top)
         filled = true;

      if(filled)
        {
         for(int j = i; j < m_fvgCount - 1; j++)
            m_fvgs[j] = m_fvgs[j + 1];
         m_fvgCount--;
         ArrayResize(m_fvgs, m_fvgCount);
        }
     }
  }

//+------------------------------------------------------------------+
//| Pine getCurrentStructure(): update pivots on a new leg            |
//+------------------------------------------------------------------+
void CSmcLuxAlgo::UpdatePivots(LuxStructState &st, const int k, const int i,
                               const bool internal, const bool equal,
                               const MqlRates &rates[])
  {
   if(i + st.len >= ArraySize(rates) || k - st.len < 0)
      return;

   int legNow = LegAt(k, st.len, m_rawHigh, m_rawLow, m_parsedHigh, m_parsedLow);

   if(legNow < 0)
      return;                            // ta.change(leg) == 0 -> no new pivot

   if(!st.legInitialised)
     {
      st.leg            = legNow;
      st.legInitialised = true;
      return;                            // Pine: ta.change on first value is na
     }

   int prev = st.leg;
   st.leg   = legNow;

   if(legNow == prev)
      return;                            // not the start of a new leg

   bool startBullish = (legNow - prev == +1);
   bool startBearish = (legNow - prev == -1);

   int srcIdx = i + st.len;              // Pine: low[size] / high[size]
   int pivotK = k - st.len;

   if(startBullish)
     {
      LuxPivot *p = &st.lowPivot;

      if(equal && p->barK >= 0 && m_atr200 > 0.0)
        {
         if(MathAbs(p->currentLevel - rates[srcIdx].low) < InpLuxEqualThreshold * m_atr200)
            m_alerts.equalLows = true;
        }

      p->lastLevel    = p->currentLevel;
      p->currentLevel = rates[srcIdx].low;
      p->crossed      = false;
      p->barTime      = rates[srcIdx].time;
      p->barK         = pivotK;

      if(!equal && !internal)
        {
         m_trailing.bottom         = p->currentLevel;
         m_trailing.lastBottomTime = p->barTime;
         m_trailing.barK           = pivotK;
        }
     }
   else if(startBearish)
     {
      LuxPivot *p = &st.highPivot;

      if(equal && p->barK >= 0 && m_atr200 > 0.0)
        {
         if(MathAbs(p->currentLevel - rates[srcIdx].high) < InpLuxEqualThreshold * m_atr200)
            m_alerts.equalHighs = true;
        }

      p->lastLevel    = p->currentLevel;
      p->currentLevel = rates[srcIdx].high;
      p->crossed      = false;
      p->barTime      = rates[srcIdx].time;
      p->barK         = pivotK;

      if(!equal && !internal)
        {
         m_trailing.top         = p->currentLevel;
         m_trailing.lastTopTime = p->barTime;
         m_trailing.barK        = pivotK;
        }
     }
  }

//+------------------------------------------------------------------+
//| Pine displayStructure(): BOS / CHoCH detection on every bar       |
//+------------------------------------------------------------------+
void CSmcLuxAlgo::DetectBreaks(LuxStructState &st, const int k, const int i,
                               const bool internal, const MqlRates &rates[])
  {
   if(i + 1 >= ArraySize(rates))
      return;                            // needs close[1]

   double closeNow  = rates[i].close;
   double closePrev = rates[i + 1].close;

   //--- confluence filter (Pine: internal only)
   bool bullishBar = true;
   bool bearishBar = true;

   if(InpLuxConfluenceFilter && internal)
     {
      double maxCO = MathMax(rates[i].close, rates[i].open);
      double minCO = MathMin(rates[i].close, rates[i].open);
      bullishBar = (rates[i].high - maxCO) > (minCO - rates[i].low);
      bearishBar = (rates[i].high - maxCO) < (minCO - rates[i].low);
     }

   //--- bullish structure break ----------------------------------
   LuxPivot *lowPivot = &st.lowPivot;
   bool extraBull = true;
   if(internal)
      extraBull = (m_internal.lowPivot.currentLevel != m_swing.lowPivot.currentLevel && bullishBar);

   if(lowPivot->currentLevel > 0.0 && !lowPivot->crossed &&
      closeNow > lowPivot->currentLevel && closePrev <= lowPivot->currentLevel &&
      extraBull)
     {
      bool isChoch = (st.trend.bias == LUX_BEARISH);

      LuxEvent e;
      e.time     = rates[i].time;
      e.level    = lowPivot->currentLevel;
      e.bias     = LUX_BULLISH;
      e.isChoch  = isChoch;
      e.internal = internal;
      e.barK     = k;
      PushEvent(e);

      if(internal)
        {
         if(isChoch) m_alerts.internalBullishCHoCH = true;
         else        m_alerts.internalBullishBOS   = true;
        }
      else
        {
         if(isChoch) m_alerts.swingBullishCHoCH = true;
         else        m_alerts.swingBullishBOS   = true;
        }

      lowPivot->crossed = true;
      st.trend.bias     = LUX_BULLISH;

      if(InpLuxUseOrderBlocks)
         StoreOrderBlock(internal, LUX_BULLISH, lowPivot->barK, k);
     }

   //--- bearish structure break ----------------------------------
   LuxPivot *highPivot = &st.highPivot;
   bool extraBear = true;
   if(internal)
      extraBear = (m_internal.highPivot.currentLevel != m_swing.highPivot.currentLevel && bearishBar);

   if(highPivot->currentLevel > 0.0 && !highPivot->crossed &&
      closeNow < highPivot->currentLevel && closePrev >= highPivot->currentLevel &&
      extraBear)
     {
      bool isChoch = (st.trend.bias == LUX_BULLISH);

      LuxEvent e;
      e.time     = rates[i].time;
      e.level    = highPivot->currentLevel;
      e.bias     = LUX_BEARISH;
      e.isChoch  = isChoch;
      e.internal = internal;
      e.barK     = k;
      PushEvent(e);

      if(internal)
        {
         if(isChoch) m_alerts.internalBearishCHoCH = true;
         else        m_alerts.internalBearishBOS   = true;
        }
      else
        {
         if(isChoch) m_alerts.swingBearishCHoCH = true;
         else        m_alerts.swingBearishBOS   = true;
        }

      highPivot->crossed = true;
      st.trend.bias      = LUX_BEARISH;

      if(InpLuxUseOrderBlocks)
         StoreOrderBlock(internal, LUX_BEARISH, highPivot->barK, k);
     }
  }

//+------------------------------------------------------------------+
//| Full rebuild over the scanned window                             |
//+------------------------------------------------------------------+
bool CSmcLuxAlgo::Refresh(void)
  {
   if(m_symbol == "" || m_tf == PERIOD_CURRENT)
      return false;

   int need = m_bars + m_swing.len + 8;

   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   int total = ArraySize(rates);

   m_alerts.Reset();

   //--- swing/internal/equal state persists between calls, but the
   //    full rebuild recomputes history deterministically.
   m_swing.Reset();
   m_internal.Reset();
   m_equal.Reset();

   m_swing.len    = MathMax(2, InpLuxSwingLength);
   m_internal.len = MathMax(2, InpLuxInternalLength);
   m_equal.len    = MathMax(1, InpLuxEqualLength);

   m_swingObCount    = 0;
   m_internalObCount = 0;
   m_fvgCount        = 0;
   m_eventCount      = 0;
   ArrayResize(m_swingOb, 0);
   ArrayResize(m_internalOb, 0);
   ArrayResize(m_fvgs, 0);
   ArrayResize(m_events, 0);

   m_trailing.top           = 0.0;
   m_trailing.bottom        = 0.0;
   m_trailing.lastTopTime   = 0;
   m_trailing.lastBottomTime= 0;
   m_trailing.barK          = 0;

   m_atr200   = SmcAtr(m_symbol, m_tf, 200, 1);
   m_cumDelta = 0.0;
   m_barCount = 0;

   //--- ATR(200) history for the high volatility bar test
   int atrHandle = SmcAtrHandle(m_symbol, m_tf, 200);
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   int atrCopied = 0;
   if(atrHandle != INVALID_HANDLE)
      atrCopied = CopyBuffer(atrHandle, 0, 0, total, atrBuf);

   //--- cumulative mean range (Pine: 'Cumulative Mean Range')
   double cumRange = 0.0;
   int    rangeBars = 0;

   //--- build per-bar arrays (k = 0 oldest)
   int window = MathMin(m_bars, total - 2);
   ArrayResize(m_parsedHigh, window);
   ArrayResize(m_parsedLow,  window);
   ArrayResize(m_rawHigh,     window);
   ArrayResize(m_rawLow,      window);
   ArrayResize(m_times,       window);

   for(int k = 0; k < window; k++)
     {
      int i = total - 1 - k;          // series index of this k
      if(i < 2)
         break;

      double atr = (atrCopied > i ? atrBuf[i] : m_atr200);
      if(atr <= 0.0)
         atr = m_atr200;

      double trValue = MathMax(rates[i].high, rates[i - 1].close) -
                       MathMin(rates[i].low,  rates[i - 1].close);
      cumRange += trValue;
      rangeBars++;

      double volMeasure = (InpLuxObFilter == LUX_OB_ATR ? atr : (rangeBars > 0 ? cumRange / rangeBars : atr));
      bool highVol = (rates[i].high - rates[i].low) >= (2.0 * volMeasure);

      m_parsedHigh[k] = (highVol ? rates[i].low  : rates[i].high);
      m_parsedLow[k]  = (highVol ? rates[i].high : rates[i].low);
      m_rawHigh[k]    = rates[i].high;
      m_rawLow[k]     = rates[i].low;
      m_times[k]      = rates[i].time;
     }

   if(window < m_swing.len + 5)
      return false;

   //--- walk the window oldest -> newest (skip warm-up bars)
   int kStart = MathMax(m_swing.len, m_internal.len) + 3;

   for(int k = kStart; k < window; k++)
     {
      int i = total - 1 - k;
      if(i < 2)
         break;

      m_lastK   = k;
      m_curHigh = rates[i].high;
      m_curLow  = rates[i].low;
      m_curClose= rates[i].close;

      //--- 1. Pine getCurrentStructure(): equal, swing, internal
      UpdatePivots(m_equal,    k, i, false, true,  rates);
      UpdatePivots(m_swing,    k, i, false, false, rates);
      UpdatePivots(m_internal, k, i, true,  false, rates);

      //--- 2. Pine displayStructure(): swing then internal
      DetectBreaks(m_swing,    k, i, false, rates);
      DetectBreaks(m_internal, k, i, true,  rates);

      //--- 3. Pine deleteFairValueGaps() runs before drawFairValueGaps()
      MitigateFvgs();

      //--- 4. Pine deleteOrderBlocks()
      MitigateOrderBlocks();

      //--- 5. Pine drawFairValueGaps()
      if(InpLuxUseFvg && (i + 2) < total)
        {
         double lastClose = rates[i + 1].close;
         double lastOpen  = rates[i + 1].open;
         double last2High = rates[i + 2].high;
         double last2Low  = rates[i + 2].low;

         double barDeltaPercent = (lastOpen != 0.0 ? (lastClose - lastOpen) / (lastOpen * 100.0) : 0.0);
         m_cumDelta += MathAbs(barDeltaPercent);
         m_barCount++;

         double threshold = 0.0;
         if(InpLuxFvgAutoThreshold && m_barCount > 0)
            threshold = (m_cumDelta / m_barCount) * 2.0;

         bool bullishFvg = (rates[i].low  > last2High && lastClose > last2High && barDeltaPercent >  threshold);
         bool bearishFvg = (rates[i].high < last2Low  && lastClose < last2Low  && -barDeltaPercent > threshold);

         if(bullishFvg)
           {
            LuxFvg f;
            f.top    = rates[i].low;
            f.bottom = last2High;
            f.bias   = LUX_BULLISH;
            f.time   = rates[i].time;
            f.barK   = k;
            ArrayResize(m_fvgs, m_fvgCount + 1);
            for(int j = m_fvgCount; j > 0; j--)
               m_fvgs[j] = m_fvgs[j - 1];
            m_fvgs[0] = f;
            m_fvgCount++;
            m_alerts.bullishFairValueGap = true;
           }

         if(bearishFvg)
           {
            LuxFvg f;
            f.top    = rates[i].high;
            f.bottom = last2Low;
            f.bias   = LUX_BEARISH;
            f.time   = rates[i].time;
            f.barK   = k;
            ArrayResize(m_fvgs, m_fvgCount + 1);
            for(int j = m_fvgCount; j > 0; j--)
               m_fvgs[j] = m_fvgs[j - 1];
            m_fvgs[0] = f;
            m_fvgCount++;
            m_alerts.bearishFairValueGap = true;
           }
        }

      //--- trailing extremes (Pine updateTrailingExtremes)
      if(m_trailing.top == 0.0 || m_trailing.bottom == 0.0)
        {
         m_trailing.top    = rates[i].high;
         m_trailing.bottom = rates[i].low;
        }
      else
        {
         if(rates[i].high > m_trailing.top)
           {
            m_trailing.top         = rates[i].high;
            m_trailing.lastTopTime = rates[i].time;
           }
         if(rates[i].low < m_trailing.bottom)
           {
            m_trailing.bottom         = rates[i].low;
            m_trailing.lastBottomTime = rates[i].time;
           }
        }
     }

   //--- premium / discount equilibrium
   if(m_trailing.top > 0.0 && m_trailing.bottom > 0.0 && m_trailing.top > m_trailing.bottom)
     {
      m_equilibrium   = (m_trailing.top + m_trailing.bottom) * 0.5;
      m_premiumLevel  = 0.95 * m_trailing.top + 0.05 * m_trailing.bottom;
      m_discountLevel = 0.95 * m_trailing.bottom + 0.05 * m_trailing.top;
     }
   else
     {
      m_equilibrium   = 0.0;
      m_premiumLevel  = 0.0;
      m_discountLevel = 0.0;
     }

   m_ready = (m_eventCount > 0 || m_swingObCount > 0 || m_fvgCount > 0);
   return m_ready;
  }

//+------------------------------------------------------------------+
//| Latest structure event of the requested kind                     |
//+------------------------------------------------------------------+
bool CSmcLuxAlgo::LastEvent(LuxEvent &out, const bool internal) const
  {
   for(int i = m_eventCount - 1; i >= 0; i--)
     {
      if(m_events[i].internal == internal)
        {
         out = m_events[i];
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::EventFresh(const LuxEvent &e, const int maxBars) const
  {
   if(e.time == 0)
      return false;

   int shift = iBarShift(m_symbol, m_tf, e.time, false);
   return (shift >= 0 && shift <= maxBars);
  }

//+------------------------------------------------------------------+
//| Nearest unmitigated order block in the requested direction       |
//+------------------------------------------------------------------+
bool CSmcLuxAlgo::NearestOrderBlock(const int bias, const double refPrice,
                                    LuxOrderBlock &out, bool internal = false) const
  {
   const int count = (internal ? m_internalObCount : m_swingObCount);
   bool found = false;
   double best = 0.0;

   for(int i = 0; i < count; i++)
     {
      LuxOrderBlock ob = (internal ? m_internalOb[i] : m_swingOb[i]);
      if(ob.bias != bias)
         continue;

      if(bias == LUX_BULLISH)
        {
         if(ob.barHigh > refPrice)
            continue;                       // zone must sit below price
         if(!found || ob.barHigh > best)
           {
            best  = ob.barHigh;
            out   = ob;
            found = true;
           }
        }
      else
        {
         if(ob.barLow < refPrice)
            continue;                       // zone must sit above price
         if(!found || ob.barLow < best)
           {
            best  = ob.barLow;
            out   = ob;
            found = true;
           }
        }
     }

   return found;
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::NearestFvg(const int bias, const double refPrice, LuxFvg &out) const
  {
   bool   found = false;
   double best  = 0.0;

   for(int i = 0; i < m_fvgCount; i++)
     {
      if(m_fvgs[i].bias != bias)
         continue;

      if(bias == LUX_BULLISH)
        {
         if(m_fvgs[i].top > refPrice)
            continue;
         if(!found || m_fvgs[i].top > best)
           {
            best  = m_fvgs[i].top;
            out   = m_fvgs[i];
            found = true;
           }
        }
      else
        {
         if(m_fvgs[i].bottom < refPrice)
            continue;
         if(!found || m_fvgs[i].bottom < best)
           {
            best  = m_fvgs[i].bottom;
            out   = m_fvgs[i];
            found = true;
           }
        }
     }

   return found;
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::GetSwingOrderBlocks(LuxOrderBlock &out[]) const
  {
   ArrayResize(out, m_swingObCount);
   for(int i = 0; i < m_swingObCount; i++)
      out[i] = m_swingOb[i];
   return (m_swingObCount > 0);
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::GetInternalOrderBlocks(LuxOrderBlock &out[]) const
  {
   ArrayResize(out, m_internalObCount);
   for(int i = 0; i < m_internalObCount; i++)
      out[i] = m_internalOb[i];
   return (m_internalObCount > 0);
  }

//+------------------------------------------------------------------+
bool CSmcLuxAlgo::GetFvgs(LuxFvg &out[]) const
  {
   ArrayResize(out, m_fvgCount);
   for(int i = 0; i < m_fvgCount; i++)
      out[i] = m_fvgs[i];
   return (m_fvgCount > 0);
  }

#endif // __SMC_LUXALGO_MQH__
//+------------------------------------------------------------------+

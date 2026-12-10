//+------------------------------------------------------------------+
//|                                                  SMC_Strategy.mqh|
//|  Trading engine built on the LuxAlgo SMC port:                   |
//|  structure event -> OB/FVG zone -> premium/discount -> plan      |
//|                                                                  |
//|  Zone concepts ported from "Smart Money Concepts [LuxAlgo]"       |
//|  (c) LuxAlgo, CC BY-NC-SA 4.0                                     |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_STRATEGY_MQH__
#define __SMC_STRATEGY_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>
#include <SMC/SMC_LuxAlgo.mqh>
#include <SMC/SMC_Risk.mqh>

//+------------------------------------------------------------------+
//| One strategy instance per symbol                                 |
//+------------------------------------------------------------------+
class CSmcStrategy
  {
private:
   string           m_symbol;
   ENUM_TIMEFRAMES  m_tf;
   CSmcLuxAlgo      m_smc;

   double           m_atr;

   bool             TryBuildPlan(const LuxEvent &ev, SMC_TradePlan &plan);
   bool             ZoneStillValid(const bool bullish, const double entryZoneLow,
                                   const double entryZoneHigh) const;

public:
                     CSmcStrategy(void);
                    ~CSmcStrategy(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf);
   bool              Refresh(void);
   bool              Evaluate(SMC_TradePlan &plan);

   int               Trend(void)      const { return m_smc.SwingTrend(); }
   int               InternalTrend(void) const { return m_smc.InternalTrend(); }
   double            Atr(void)        const { return m_atr; }
   string            Symbol(void)     const { return m_symbol; }
   ENUM_TIMEFRAMES   Timeframe(void)  const { return m_tf; }

   CSmcLuxAlgo      *Smc(void) { return &m_smc; }
  };

//+------------------------------------------------------------------+
CSmcStrategy::CSmcStrategy(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_atr(0.0)
  {
  }

//+------------------------------------------------------------------+
bool CSmcStrategy::Init(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   m_symbol = symbol;
   m_tf     = tf;

   if(!m_smc.Init(symbol, tf, InpLuxScanBars))
      return false;

   return true;
  }

//+------------------------------------------------------------------+
bool CSmcStrategy::Refresh(void)
  {
   if(Bars(m_symbol, m_tf) < 300)
     {
      SmcLog(StringFormat("%s: waiting for history (%d bars)", m_symbol, Bars(m_symbol, m_tf)));
      return false;
     }

   if(!m_smc.Refresh())
      return false;

   m_atr = m_smc.AtrMeasure();
   if(m_atr <= 0.0)
      m_atr = SmcAtr(m_symbol, m_tf, 14, 1);

   return (m_atr > 0.0);
  }

//+------------------------------------------------------------------+
//| Zone is dead when price already closed through it                 |
//+------------------------------------------------------------------+
bool CSmcStrategy::ZoneStillValid(const bool bullish, const double entryZoneLow,
                                  const double entryZoneHigh) const
  {
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, 3, rates))
      return false;

   double close1 = rates[1].close;

   if(bullish)
      return (close1 > entryZoneLow - m_atr * 0.5);
   else
      return (close1 < entryZoneHigh + m_atr * 0.5);
  }

//+------------------------------------------------------------------+
//| Turn one structure event into a trade plan                        |
//+------------------------------------------------------------------+
bool CSmcStrategy::TryBuildPlan(const LuxEvent &ev, SMC_TradePlan &plan)
  {
   bool bullish = (ev.bias == LUX_BULLISH);

   //--- 1. CHoCH requirement -------------------------------------
   if(InpRequireChoch && !ev.isChoch)
      return false;

   //--- 2. premium / discount filter -----------------------------
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, 3, rates))
      return false;

   double close1 = rates[1].close;

   if(InpUsePremiumDiscount)
     {
      if(bullish && !m_smc.IsInDiscount(close1))
         return false;
      if(!bullish && !m_smc.IsInPremium(close1))
         return false;
     }

   //--- 3. entry zone: order block, otherwise FVG ----------------
   LuxOrderBlock ob;
   LuxFvg        fvg;
   bool          hasOb  = false;
   bool          hasFvg = false;

   int bias = (bullish ? LUX_BULLISH : LUX_BEARISH);

   if(InpLuxUseOrderBlocks)
     {
      if(InpLuxUseSwingOb)
         hasOb = m_smc.NearestOrderBlock(bias, close1, ob, false);

      if(!hasOb && InpLuxUseInternalOb)
         hasOb = m_smc.NearestOrderBlock(bias, close1, ob, true);
     }

   if(InpLuxUseFvg)
      hasFvg = m_smc.NearestFvg(bias, close1, fvg);

   if(!hasOb && !hasFvg)
      return false;

   //--- 4. geometry ---------------------------------------------
   double zoneLow  = 0.0;
   double zoneHigh = 0.0;
   double entry    = 0.0;
   bool   useOb    = hasOb;

   if(hasOb && hasFvg && !InpLuxPreferOb)
      useOb = false;

   if(useOb)
     {
      zoneLow  = ob.barLow;
      zoneHigh = ob.barHigh;
      // entry at the proximal edge of the block
      entry    = (bullish ? ob.barHigh : ob.barLow);
      plan.setup = SMC_SETUP_OB;
     }
   else
     {
      zoneLow  = fvg.bottom;
      zoneHigh = fvg.top;
      entry    = (bullish ? fvg.top : fvg.bottom);
      plan.setup = SMC_SETUP_FVG;
     }

   //--- invalidate degenerate zones (high volatility parsed bars) -
   double zoneSize = MathAbs(zoneHigh - zoneLow);
   if(zoneSize <= 0.0)
      return false;

   // never chase: if price already passed the entry, use market
   if(bullish && entry > close1)
      return false;
   if(!bullish && entry < close1)
      return false;

   if(!ZoneStillValid(bullish, zoneLow, zoneHigh))
      return false;

   //--- 5. stops -------------------------------------------------
   double buffer = m_atr * InpSlBufferAtr;
   double sl     = (bullish ? zoneLow - buffer : zoneHigh + buffer);
   double risk   = MathAbs(entry - sl);

   if(risk < m_atr * 0.10)
      return false;

   double tp = 0.0;
   if(InpTpMode == TP_FIXED_RR)
     {
      tp = (bullish ? entry + risk * InpTpRR : entry - risk * InpTpRR);
     }
   else
     {
      // target: opposite extreme of the trailing range (strong high/low)
      double target = (bullish ? m_smc.StrongHigh() : m_smc.StrongLow());
      bool   ok     = (bullish ? (target > entry + risk * InpMinRR)
                               : (target < entry - risk * InpMinRR));

      if(ok)
         tp = target;
      else
        {
         // fall back to the equilibrium level, then to a fixed RR
         double eq = m_smc.Equilibrium();
         if(bullish && eq > entry + risk * InpMinRR)
            tp = eq;
         else if(!bullish && eq > 0.0 && eq < entry - risk * InpMinRR)
            tp = eq;
         else
            tp = (bullish ? entry + risk * MathMax(InpMinRR, InpTpRR)
                          : entry - risk * MathMax(InpMinRR, InpTpRR));
        }
     }

   double rr = (risk > 0.0 ? MathAbs(tp - entry) / risk : 0.0);
   if(rr < InpMinRR)
      return false;

   //--- 6. assemble ---------------------------------------------
   plan.signal     = (bullish ? SMC_SIGNAL_BUY : SMC_SIGNAL_SELL);
   plan.entry      = SmcNormalizePrice(m_symbol, entry);
   plan.stopLoss   = SmcNormalizePrice(m_symbol, sl);
   plan.takeProfit = SmcNormalizePrice(m_symbol, tp);
   plan.riskPoints = SmcPriceToPoints(m_symbol, risk);
   plan.rr         = rr;
   plan.valid      = true;

   string zoneName = (plan.setup == SMC_SETUP_OB ? "OB" : "FVG");
   if(useOb && hasOb)
     {
      bool isSwingOb = true;
      LuxOrderBlock tmp;
      if(m_smc.NearestOrderBlock(bias, close1, tmp, true) &&
         MathAbs(tmp.barTime - ob.barTime) == 0)
         isSwingOb = false;
      zoneName = StringFormat("%s %s", (isSwingOb ? "Swing" : "Internal"), "OB");
     }

   plan.reason = StringFormat("%s %s | %s | RR %.2f%s",
                              (ev.isChoch ? "CHoCH" : "BOS"),
                              (bullish ? "Bullish" : "Bearish"),
                              zoneName,
                              rr,
                              (InpUsePremiumDiscount
                               ? (bullish ? " | discount" : " | premium")
                               : ""));

   ENUM_ORDER_TYPE type = (bullish ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT);
   if(!CSmcRisk::ValidateStops(m_symbol, type, plan.entry, plan.stopLoss, plan.takeProfit))
     {
      plan.valid  = false;
      plan.reason = "Invalid stops for broker constraints";
     }

   return plan.valid;
  }

//+------------------------------------------------------------------+
//| Public evaluation: newest fresh swing event wins                  |
//+------------------------------------------------------------------+
bool CSmcStrategy::Evaluate(SMC_TradePlan &plan)
  {
   plan.valid  = false;
   plan.signal = SMC_SIGNAL_NONE;
   plan.setup  = SMC_SETUP_NONE;
   plan.reason = "";

   if(m_atr <= 0.0)
      return false;

   LuxEvent swingEvent;
   if(!m_smc.LastEvent(swingEvent, false))
      return false;

   int maxBars = (InpMaxEventBars > 0 ? InpMaxEventBars : 30);
   if(!m_smc.EventFresh(swingEvent, maxBars))
      return false;

   return TryBuildPlan(swingEvent, plan);
  }

#endif // __SMC_STRATEGY_MQH__
//+------------------------------------------------------------------+

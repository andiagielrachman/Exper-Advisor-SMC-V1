//+------------------------------------------------------------------+
//|                                                  SMC_Strategy.mqh|
//|  Confluence engine: structure + OB/FVG + liquidity -> trade plan  |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_STRATEGY_MQH__
#define __SMC_STRATEGY_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>
#include <SMC/SMC_Structure.mqh>
#include <SMC/SMC_Zones.mqh>
#include <SMC/SMC_Liquidity.mqh>
#include <SMC/SMC_Risk.mqh>

//+------------------------------------------------------------------+
//| One strategy instance per symbol                                 |
//+------------------------------------------------------------------+
class CSmcStrategy
  {
private:
   string           m_symbol;
   ENUM_TIMEFRAMES  m_tf;

   CSmcStructure    m_structure;
   CSmcZones        m_zones;
   CSmcLiquidity    m_liquidity;

   double           m_atr;
   datetime         m_lastBar;

   bool             ZoneInvalidated(const double refPrice, const bool bullish);

public:
                     CSmcStrategy(void);
                    ~CSmcStrategy(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf);
   bool              Refresh(void);

   bool              Evaluate(SMC_TradePlan &plan);   // full confluence check

   ENUM_SMC_TREND    Trend(void) const { return m_structure.Trend(); }
   double            Atr(void)   const { return m_atr; }
   string            Symbol(void) const { return m_symbol; }
   ENUM_TIMEFRAMES   Timeframe(void) const { return m_tf; }

   CSmcStructure    *Structure(void) { return &m_structure; }
   CSmcZones        *Zones(void)     { return &m_zones; }
   CSmcLiquidity    *Liquidity(void) { return &m_liquidity; }
  };

//+------------------------------------------------------------------+
CSmcStrategy::CSmcStrategy(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_atr(0.0),
   m_lastBar(0)
  {
  }

//+------------------------------------------------------------------+
bool CSmcStrategy::Init(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   m_symbol = symbol;
   m_tf     = tf;

   if(!m_structure.Init(symbol, tf, InpSwingLookback))
      return false;

   if(!m_zones.Init(symbol, tf))
      return false;

   if(!m_liquidity.Init(symbol, tf))
      return false;

   return true;
  }

//+------------------------------------------------------------------+
bool CSmcStrategy::Refresh(void)
  {
   m_atr = SmcAtr(m_symbol, m_tf, 14, 1);
   if(m_atr <= 0.0)
      return false;

   // price data must be synchronised before indicators are trusted
   if(Bars(m_symbol, m_tf) < InpStructureDepth)
     {
      SmcLog(StringFormat("%s: not enough bars yet (%d)", m_symbol, Bars(m_symbol, m_tf)));
      return false;
     }

   if(!m_structure.Refresh(InpStructureDepth))
      return false;

   if(!m_zones.Refresh())
      return false;

   if(!m_liquidity.Refresh())
      return false;

   return true;
  }

//+------------------------------------------------------------------+
//| Is the chosen zone already consumed by the current price?         |
//+------------------------------------------------------------------+
bool CSmcStrategy::ZoneInvalidated(const double refPrice, const bool bullish)
  {
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, 3, rates))
      return true;

   double close1 = rates[1].close;

   // For a demand zone we do not want price already trading far below it
   if(bullish)
     {
      SMC_OrderBlock ob;
      SMC_Fvg        fvg;
      bool           hasOb = false, hasFvg = false;

      if(!m_zones.FindBullEntry(refPrice, ob, fvg, hasOb, hasFvg))
         return true;

      double floor = (hasOb ? ob.low : DBL_MAX);
      if(hasFvg)
         floor = MathMin(floor, fvg.lower);

      if(close1 < floor - m_atr * 0.5)
         return true;   // zone violated, setup dead
     }
   else
     {
      SMC_OrderBlock ob;
      SMC_Fvg        fvg;
      bool           hasOb = false, hasFvg = false;

      if(!m_zones.FindBearEntry(refPrice, ob, fvg, hasOb, hasFvg))
         return true;

      double ceiling = (hasOb ? ob.high : -DBL_MAX);
      if(hasFvg)
         ceiling = MathMax(ceiling, fvg.upper);

      if(close1 > ceiling + m_atr * 0.5)
         return true;
     }

   return false;
  }

//+------------------------------------------------------------------+
//| Full confluence evaluation for the current bar                    |
//+------------------------------------------------------------------+
bool CSmcStrategy::Evaluate(SMC_TradePlan &plan)
  {
   plan.valid  = false;
   plan.signal = SMC_SIGNAL_NONE;
   plan.setup  = SMC_SETUP_NONE;
   plan.reason = "";

   if(m_symbol == "" || m_atr <= 0.0)
      return false;

   //--- 1. structure must have produced a recent event ------------
   SMC_StructureEvent ev;
   if(!m_structure.LastEvent(ev))
      return false;

   if(InpRequireChoch && ev.event != SMC_EVENT_CHOCH)
      return false;

   if(!m_structure.EventIsFresh(InpMaxZoneAge / 2 + 10))
      return false;

   //--- 2. direction from the event ------------------------------
   ENUM_SMC_SIGNAL dir = SMC_SIGNAL_NONE;
   if(ev.event == SMC_EVENT_CHOCH || ev.event == SMC_EVENT_BOS)
      dir = (ev.trend == SMC_TREND_BULL ? SMC_SIGNAL_BUY : SMC_SIGNAL_SELL);

   if(dir == SMC_SIGNAL_NONE)
      return false;

   //--- 3. liquidity sweep confirmation --------------------------
   if(InpUseLiquiditySweep)
     {
      ENUM_SWEEP_SIDE sweep = m_liquidity.RecentSweep(InpLiquidityLookback / 2);
      if(dir == SMC_SIGNAL_BUY && sweep == SWEEP_HIGH)
         return false;   // high swept -> bearish intent, skip long
      if(dir == SMC_SIGNAL_SELL && sweep == SWEEP_LOW)
         return false;
     }

   //--- 4. entry zone (OB and/or FVG) ----------------------------
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, 3, rates))
      return false;

   double close1 = rates[1].close;

   SMC_OrderBlock   ob;
   SMC_Fvg          fvg;
   bool             hasOb = false, hasFvg = false;
   bool             found = false;

   if(dir == SMC_SIGNAL_BUY)
      found = m_zones.FindBullEntry(close1, ob, fvg, hasOb, hasFvg);
   else
      found = m_zones.FindBearEntry(close1, ob, fvg, hasOb, hasFvg);

   if(!found)
      return false;

   if(ZoneInvalidated(close1, dir == SMC_SIGNAL_BUY))
      return false;

   //--- 5. build entry, SL, TP ----------------------------------
   plan.signal = dir;

   if(hasOb && hasFvg)
     {
      // check overlap -> strongest setup
      bool overlap = (ob.low <= fvg.upper && fvg.lower <= ob.high);
      plan.setup = (overlap ? SMC_SETUP_BOTH : SMC_SETUP_OB);
     }
   else if(hasOb)
      plan.setup = SMC_SETUP_OB;
   else if(hasFvg)
      plan.setup = SMC_SETUP_FVG;
   else
      return false;

   // entry at the near edge of the deepest available zone
   double entry = 0.0, zoneLow = 0.0, zoneHigh = 0.0;

   if(dir == SMC_SIGNAL_BUY)
     {
      zoneLow  = (hasOb ? ob.low : DBL_MAX);
      zoneHigh = (hasOb ? ob.high : -DBL_MAX);
      if(hasFvg)
        {
         zoneLow  = MathMin(zoneLow, fvg.lower);
         zoneHigh = MathMax(zoneHigh, fvg.upper);
        }

      // entry at the proximal edge (top of demand)
      entry = zoneHigh;
     }
   else
     {
      zoneLow  = (hasOb ? ob.low : DBL_MAX);
      zoneHigh = (hasOb ? ob.high : -DBL_MAX);
      if(hasFvg)
        {
         zoneLow  = MathMin(zoneLow, fvg.lower);
         zoneHigh = MathMax(zoneHigh, fvg.upper);
        }

      // entry at the proximal edge (bottom of supply)
      entry = zoneLow;
     }

   // if the zone is already behind price, use market-at-close entry
   if(dir == SMC_SIGNAL_BUY && entry > close1)
      entry = close1;
   if(dir == SMC_SIGNAL_SELL && entry < close1)
      entry = close1;

   double buffer = m_atr * InpSlBufferAtr;
   double sl     = 0.0;

   if(dir == SMC_SIGNAL_BUY)
      sl = zoneLow - buffer;
   else
      sl = zoneHigh + buffer;

   double risk = MathAbs(entry - sl);
   if(risk < m_atr * 0.15)
      return false;   // zone too tight to be tradeable

   double tp = 0.0;
   if(InpTpMode == TP_FIXED_RR)
     {
      tp = (dir == SMC_SIGNAL_BUY ? entry + risk * InpTpRR : entry - risk * InpTpRR);
     }
   else
     {
      double target = 0.0;
      bool   hasTarget = (dir == SMC_SIGNAL_BUY
                          ? m_liquidity.NextTargetAbove(entry, target)
                          : m_liquidity.NextTargetBelow(entry, target));

      if(hasTarget && MathAbs(target - entry) >= risk * InpMinRR)
         tp = target;
      else
         tp = (dir == SMC_SIGNAL_BUY ? entry + risk * MathMax(InpMinRR, InpTpRR)
                                     : entry - risk * MathMax(InpMinRR, InpTpRR));
     }

   double rr = (risk > 0.0 ? MathAbs(tp - entry) / risk : 0.0);
   if(rr < InpMinRR)
      return false;

   plan.entry    = SmcNormalizePrice(m_symbol, entry);
   plan.stopLoss = SmcNormalizePrice(m_symbol, sl);
   plan.takeProfit = SmcNormalizePrice(m_symbol, tp);
   plan.riskPoints = SmcPriceToPoints(m_symbol, risk);
   plan.rr       = rr;
   plan.valid    = true;
   plan.reason   = StringFormat("%s %s | %s | RR %.2f",
                               EnumToString(ev.event),
                               (dir == SMC_SIGNAL_BUY ? "Bullish" : "Bearish"),
                               (plan.setup == SMC_SETUP_OB   ? "OB" :
                                plan.setup == SMC_SETUP_FVG  ? "FVG" : "OB+FVG"),
                               rr);

   ENUM_ORDER_TYPE type = (dir == SMC_SIGNAL_BUY ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT);
   if(!CSmcRisk::ValidateStops(m_symbol, type, plan.entry, plan.stopLoss, plan.takeProfit))
     {
      plan.valid  = false;
      plan.reason = "Invalid stops for broker constraints";
     }

   return plan.valid;
  }

#endif // __SMC_STRATEGY_MQH__
//+------------------------------------------------------------------+

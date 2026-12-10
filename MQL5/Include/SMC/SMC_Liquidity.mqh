//+------------------------------------------------------------------+
//|                                                 SMC_Liquidity.mqh|
//|    Equal highs/lows, liquidity pools, sweeps and the next target  |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_LIQUIDITY_MQH__
#define __SMC_LIQUIDITY_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>

//+------------------------------------------------------------------+
//| Liquidity engine                                                 |
//+------------------------------------------------------------------+
class CSmcLiquidity
  {
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_tf;
   double            m_atr;

   double            m_highs[];    // recent swing highs (liquidity above)
   double            m_lows[];     // recent swing lows  (liquidity below)
   int               m_highCount;
   int               m_lowCount;

   void              CollectSwings(const MqlRates &rates[], const int count, const int lb);

public:
                     CSmcLiquidity(void);
                    ~CSmcLiquidity(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf);
   bool              Refresh(void);

   bool              SweptHigh(const int recentBars) const;   // recent high taken out then rejected
   bool              SweptLow(const int recentBars) const;
   ENUM_SWEEP_SIDE   RecentSweep(const int recentBars) const;

   bool              NextTargetAbove(const double price, double &target) const;
   bool              NextTargetBelow(const double price, double &target) const;

   int               PoolCount(void) const { return m_highCount + m_lowCount; }
  };

//+------------------------------------------------------------------+
CSmcLiquidity::CSmcLiquidity(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_atr(0.0),
   m_highCount(0),
   m_lowCount(0)
  {
  }

//+------------------------------------------------------------------+
bool CSmcLiquidity::Init(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   m_symbol = symbol;
   m_tf     = tf;
   return (m_symbol != "" && m_tf != PERIOD_CURRENT);
  }

//+------------------------------------------------------------------+
void CSmcLiquidity::CollectSwings(const MqlRates &rates[], const int count, const int lb)
  {
   ArrayResize(m_highs, 0);
   ArrayResize(m_lows, 0);
   m_highCount = 0;
   m_lowCount  = 0;

   int limit = MathMin(count - lb - 1, InpLiquidityLookback + lb);

   for(int i = lb + 1; i <= limit; i++)
     {
      bool isHigh = true, isLow = true;
      for(int k = 1; k <= lb; k++)
        {
         if(rates[i + k].high >= rates[i].high || rates[i - k].high > rates[i].high)
            isHigh = false;
         if(rates[i + k].low  <= rates[i].low  || rates[i - k].low  < rates[i].low)
            isLow = false;
         if(!isHigh && !isLow)
            break;
        }

      if(isHigh)
        {
         ArrayResize(m_highs, m_highCount + 1);
         m_highs[m_highCount] = rates[i].high;
         m_highCount++;
        }
      else if(isLow)
        {
         ArrayResize(m_lows, m_lowCount + 1);
         m_lows[m_lowCount] = rates[i].low;
         m_lowCount++;
        }
     }
  }

//+------------------------------------------------------------------+
bool CSmcLiquidity::Refresh(void)
  {
   if(m_symbol == "" || m_tf == PERIOD_CURRENT)
      return false;

   m_atr = SmcAtr(m_symbol, m_tf, 14, 1);
   if(m_atr <= 0.0)
      return false;

   int need = InpLiquidityLookback + InpSwingLookback * 2 + 5;
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   CollectSwings(rates, ArraySize(rates), MathMax(2, InpSwingLookback));
   return (m_highCount + m_lowCount) > 0;
  }

//+------------------------------------------------------------------+
//| Did price sweep a prior high within the last N bars?             |
//| Sweep = wick above a known high but close back below it          |
//+------------------------------------------------------------------+
bool CSmcLiquidity::SweptHigh(const int recentBars) const
  {
   if(m_highCount == 0)
      return false;

   MqlRates rates[];
   int need = recentBars + 3;
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   for(int i = 1; i <= recentBars && i < ArraySize(rates) - 1; i++)
     {
      for(int h = 0; h < m_highCount; h++)
        {
         double level = m_highs[h];
         if(rates[i].high > level && rates[i].close < level)
            return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
bool CSmcLiquidity::SweptLow(const int recentBars) const
  {
   if(m_lowCount == 0)
      return false;

   MqlRates rates[];
   int need = recentBars + 3;
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   for(int i = 1; i <= recentBars && i < ArraySize(rates) - 1; i++)
     {
      for(int l = 0; l < m_lowCount; l++)
        {
         double level = m_lows[l];
         if(rates[i].low < level && rates[i].close > level)
            return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
ENUM_SWEEP_SIDE CSmcLiquidity::RecentSweep(const int recentBars) const
  {
   bool sh = SweptHigh(recentBars);
   bool sl = SweptLow(recentBars);

   if(sh && !sl) return SWEEP_HIGH;
   if(sl && !sh) return SWEEP_LOW;
   return SWEEP_NONE;
  }

//+------------------------------------------------------------------+
//| Nearest liquidity pool above a price (take-profit candidate)     |
//+------------------------------------------------------------------+
bool CSmcLiquidity::NextTargetAbove(const double price, double &target) const
  {
   double best = DBL_MAX;
   for(int i = 0; i < m_highCount; i++)
     {
      if(m_highs[i] > price && m_highs[i] < best)
         best = m_highs[i];
     }

   if(best == DBL_MAX)
      return false;

   target = best;
   return true;
  }

//+------------------------------------------------------------------+
bool CSmcLiquidity::NextTargetBelow(const double price, double &target) const
  {
   double best = -DBL_MAX;
   for(int i = 0; i < m_lowCount; i++)
     {
      if(m_lows[i] < price && m_lows[i] > best)
         best = m_lows[i];
     }

   if(best == -DBL_MAX)
      return false;

   target = best;
   return true;
  }

#endif // __SMC_LIQUIDITY_MQH__
//+------------------------------------------------------------------+

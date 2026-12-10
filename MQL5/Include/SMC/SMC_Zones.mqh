//+------------------------------------------------------------------+
//|                                                     SMC_Zones.mqh|
//|            Order Block & Fair Value Gap detection / tracking     |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_ZONES_MQH__
#define __SMC_ZONES_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>

//+------------------------------------------------------------------+
//| Zone scanner for one symbol + timeframe                          |
//+------------------------------------------------------------------+
class CSmcZones
  {
private:
   string           m_symbol;
   ENUM_TIMEFRAMES  m_tf;
   double           m_atr;

   SMC_OrderBlock   m_obs[];
   int              m_obCount;
   SMC_Fvg          m_fvgs[];
   int              m_fvgCount;

   void             Clear(void);
   bool             BuildOrderBlocks(const MqlRates &rates[], const int count);
   bool             BuildFvgs(const MqlRates &rates[], const int count);
   bool             Overlaps(const double aLow, const double aHigh,
                             const double bLow, const double bHigh) const;

public:
                     CSmcZones(void);
                    ~CSmcZones(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf);
   bool              Refresh(void);

   int               OrderBlockCount(void) const { return m_obCount; }
   int               FvgCount(void)        const { return m_fvgCount; }

   // nearest bull/bear zone in the requested direction
   bool              FindBullEntry(const double refPrice, SMC_OrderBlock &ob, SMC_Fvg &fvg, bool &hasOb, bool &hasFvg) const;
   bool              FindBearEntry(const double refPrice, SMC_OrderBlock &ob, SMC_Fvg &fvg, bool &hasOb, bool &hasFvg) const;

   bool              GetOrderBlocks(SMC_OrderBlock &out[]) const;
   bool              GetFvgs(SMC_Fvg &out[]) const;
  };

//+------------------------------------------------------------------+
CSmcZones::CSmcZones(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_atr(0.0),
   m_obCount(0),
   m_fvgCount(0)
  {
  }

//+------------------------------------------------------------------+
void CSmcZones::Clear(void)
  {
   ArrayResize(m_obs, 0);
   ArrayResize(m_fvgs, 0);
   m_obCount  = 0;
   m_fvgCount = 0;
  }

//+------------------------------------------------------------------+
bool CSmcZones::Overlaps(const double aLow, const double aHigh,
                         const double bLow, const double bHigh) const
  {
   return (aLow <= bHigh && bLow <= aHigh);
  }

//+------------------------------------------------------------------+
bool CSmcZones::Init(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   m_symbol = symbol;
   m_tf     = tf;
   return (m_symbol != "" && m_tf != PERIOD_CURRENT);
  }

//+------------------------------------------------------------------+
//| Rebuild the OB and FVG lists from the recent price action        |
//+------------------------------------------------------------------+
bool CSmcZones::Refresh(void)
  {
   if(m_symbol == "" || m_tf == PERIOD_CURRENT)
      return false;

   int need = InpMaxZoneAge + InpStructureDepth / 2 + 10;
   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   m_atr = SmcAtr(m_symbol, m_tf, 14, 1);
   if(m_atr <= 0.0)
      return false;

   Clear();

   if(InpUseOrderBlocks)
      BuildOrderBlocks(rates, ArraySize(rates));

   if(InpUseFvg)
      BuildFvgs(rates, ArraySize(rates));

   return true;
  }

//+------------------------------------------------------------------+
//| Order blocks: last opposite candle before a displacement leg     |
//+------------------------------------------------------------------+
bool CSmcZones::BuildOrderBlocks(const MqlRates &rates[], const int count)
  {
   int limit = MathMin(count - 2, InpMaxZoneAge + 10);
   double minBody = m_atr * InpMinDisplacement;

   for(int i = 1; i < limit; i++)
     {
      // bullish OB: bearish candle followed by strong bullish displacement
      if(rates[i].close < rates[i].open)
        {
         double move = rates[i - 1].close - rates[i - 1].open;
         if(move >= minBody && rates[i - 1].close > rates[i].high)
           {
            SMC_OrderBlock ob;
            ob.high      = rates[i].high;
            ob.low       = rates[i].low;
            ob.time      = rates[i].time;
            ob.bullish   = true;
            ob.mitigated = false;
            ob.origin    = rates[i - 1].close;

            // mitigation check: has price traded back into the zone?
            for(int k = i - 1; k >= 1; k--)
              {
               if(rates[k].low <= ob.high)
                 {
                  ob.mitigated = true;
                  break;
                 }
              }

            if(!ob.mitigated)
              {
               ArrayResize(m_obs, m_obCount + 1);
               m_obs[m_obCount] = ob;
               m_obCount++;
              }
           }
        }

      // bearish OB: bullish candle followed by strong bearish displacement
      if(rates[i].close > rates[i].open)
        {
         double move = rates[i - 1].open - rates[i - 1].close;
         if(move >= minBody && rates[i - 1].close < rates[i].low)
           {
            SMC_OrderBlock ob;
            ob.high      = rates[i].high;
            ob.low       = rates[i].low;
            ob.time      = rates[i].time;
            ob.bullish   = false;
            ob.mitigated = false;
            ob.origin    = rates[i - 1].close;

            for(int k = i - 1; k >= 1; k--)
              {
               if(rates[k].high >= ob.low)
                 {
                  ob.mitigated = true;
                  break;
                 }
              }

            if(!ob.mitigated)
              {
               ArrayResize(m_obs, m_obCount + 1);
               m_obs[m_obCount] = ob;
               m_obCount++;
              }
           }
        }
     }

   return (m_obCount > 0);
  }

//+------------------------------------------------------------------+
//| Fair value gaps: three-candle imbalance                           |
//+------------------------------------------------------------------+
bool CSmcZones::BuildFvgs(const MqlRates &rates[], const int count)
  {
   int limit = MathMin(count - 3, InpMaxZoneAge + 10);

   for(int i = 1; i < limit; i++)
     {
      // bullish FVG: low of candle i-1 above high of candle i+1
      if(rates[i - 1].low > rates[i + 1].high)
        {
         double gap = rates[i - 1].low - rates[i + 1].high;
         if(gap >= m_atr * InpMinDisplacement * 0.25)
           {
            SMC_Fvg f;
            f.upper   = rates[i - 1].low;
            f.lower   = rates[i + 1].high;
            f.time    = rates[i].time;
            f.bullish = true;
            f.filled  = false;

            for(int k = i - 1; k >= 1; k--)
              {
               if(rates[k].low <= f.upper)
                 {
                  f.filled = true;
                  break;
                 }
              }

            if(!f.filled)
              {
               ArrayResize(m_fvgs, m_fvgCount + 1);
               m_fvgs[m_fvgCount] = f;
               m_fvgCount++;
              }
           }
        }

      // bearish FVG: high of candle i-1 below low of candle i+1
      if(rates[i - 1].high < rates[i + 1].low)
        {
         double gap = rates[i + 1].low - rates[i - 1].high;
         if(gap >= m_atr * InpMinDisplacement * 0.25)
           {
            SMC_Fvg f;
            f.upper   = rates[i + 1].low;
            f.lower   = rates[i - 1].high;
            f.time    = rates[i].time;
            f.bullish = false;
            f.filled  = false;

            for(int k = i - 1; k >= 1; k--)
              {
               if(rates[k].high >= f.lower)
                 {
                  f.filled = true;
                  break;
                 }
              }

            if(!f.filled)
              {
               ArrayResize(m_fvgs, m_fvgCount + 1);
               m_fvgs[m_fvgCount] = f;
               m_fvgCount++;
              }
           }
        }
     }

   return (m_fvgCount > 0);
  }

//+------------------------------------------------------------------+
//| Best bullish (demand) zone below the reference price             |
//+------------------------------------------------------------------+
bool CSmcZones::FindBullEntry(const double refPrice, SMC_OrderBlock &ob, SMC_Fvg &fvg,
                              bool &hasOb, bool &hasFvg) const
  {
   hasOb  = false;
   hasFvg = false;

   double bestObHigh = 0.0;
   for(int i = 0; i < m_obCount; i++)
     {
      if(!m_obs[i].bullish)
         continue;
      if(m_obs[i].high > refPrice)
         continue;
      if(m_obs[i].high > bestObHigh)
        {
         bestObHigh = m_obs[i].high;
         ob         = m_obs[i];
         hasOb      = true;
        }
     }

   double bestFvgUpper = 0.0;
   for(int i = 0; i < m_fvgCount; i++)
     {
      if(!m_fvgs[i].bullish)
         continue;
      if(m_fvgs[i].upper > refPrice)
         continue;
      if(m_fvgs[i].upper > bestFvgUpper)
        {
         bestFvgUpper = m_fvgs[i].upper;
         fvg          = m_fvgs[i];
         hasFvg       = true;
        }
     }

   return (hasOb || hasFvg);
  }

//+------------------------------------------------------------------+
//| Best bearish (supply) zone above the reference price             |
//+------------------------------------------------------------------+
bool CSmcZones::FindBearEntry(const double refPrice, SMC_OrderBlock &ob, SMC_Fvg &fvg,
                              bool &hasOb, bool &hasFvg) const
  {
   hasOb  = false;
   hasFvg = false;

   double bestObLow = DBL_MAX;
   for(int i = 0; i < m_obCount; i++)
     {
      if(m_obs[i].bullish)
         continue;
      if(m_obs[i].low < refPrice)
         continue;
      if(m_obs[i].low < bestObLow)
        {
         bestObLow = m_obs[i].low;
         ob        = m_obs[i];
         hasOb     = true;
        }
     }

   double bestFvgLower = DBL_MAX;
   for(int i = 0; i < m_fvgCount; i++)
     {
      if(m_fvgs[i].bullish)
         continue;
      if(m_fvgs[i].lower < refPrice)
         continue;
      if(m_fvgs[i].lower < bestFvgLower)
        {
         bestFvgLower = m_fvgs[i].lower;
         fvg          = m_fvgs[i];
         hasFvg       = true;
        }
     }

   return (hasOb || hasFvg);
  }

//+------------------------------------------------------------------+
bool CSmcZones::GetOrderBlocks(SMC_OrderBlock &out[]) const
  {
   ArrayResize(out, m_obCount);
   for(int i = 0; i < m_obCount; i++)
      out[i] = m_obs[i];
   return (m_obCount > 0);
  }

//+------------------------------------------------------------------+
bool CSmcZones::GetFvgs(SMC_Fvg &out[]) const
  {
   ArrayResize(out, m_fvgCount);
   for(int i = 0; i < m_fvgCount; i++)
      out[i] = m_fvgs[i];
   return (m_fvgCount > 0);
  }

#endif // __SMC_ZONES_MQH__
//+------------------------------------------------------------------+

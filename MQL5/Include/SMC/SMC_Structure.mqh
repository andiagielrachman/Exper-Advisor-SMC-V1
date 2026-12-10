//+------------------------------------------------------------------+
//|                                                SMC_Structure.mqh |
//|      Swing detection, trend classification, BOS and CHoCH        |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_STRUCTURE_MQH__
#define __SMC_STRUCTURE_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>

//+------------------------------------------------------------------+
//| Swing / structure engine for one symbol + timeframe              |
//+------------------------------------------------------------------+
class CSmcStructure
  {
private:
   string           m_symbol;
   ENUM_TIMEFRAMES  m_tf;
   int              m_lookback;

   SMC_Swing        m_swings[];      // newest first
   int              m_swingCount;

   ENUM_SMC_TREND   m_trend;
   double           m_lastSwingHigh;
   double           m_lastSwingLow;
   datetime         m_lastEventTime;
   SMC_StructureEvent m_lastEvent;

   bool             IsSwingHigh(const MqlRates &rates[], const int i, const int lb) const;
   bool             IsSwingLow(const MqlRates &rates[], const int i, const int lb) const;
   void             AddSwing(const SMC_Swing &s);
   void             ResetSwings();

public:
                     CSmcStructure(void);
                    ~CSmcStructure(void) {}

   bool              Init(const string symbol, const ENUM_TIMEFRAMES tf, const int lookback);
   bool              Refresh(const int bars = 0);

   ENUM_SMC_TREND    Trend(void)            const { return m_trend; }
   double            LastSwingHigh(void)    const { return m_lastSwingHigh; }
   double            LastSwingLow(void)     const { return m_lastSwingLow; }
   int               SwingCount(void)       const { return m_swingCount; }

   bool              LastEvent(SMC_StructureEvent &out) const;
   bool              GetSwings(SMC_Swing &out[]) const;
   bool              EventIsFresh(const int maxBarsAgo) const;
  };


//+------------------------------------------------------------------+
CSmcStructure::CSmcStructure(void):
   m_symbol(""),
   m_tf(PERIOD_CURRENT),
   m_lookback(5),
   m_swingCount(0),
   m_trend(SMC_TREND_NONE),
   m_lastSwingHigh(0.0),
   m_lastSwingLow(0.0),
   m_lastEventTime(0)
  {
   m_lastEvent.event = SMC_EVENT_NONE;
   m_lastEvent.valid = false;
  }

//+------------------------------------------------------------------+
bool CSmcStructure::Init(const string symbol, const ENUM_TIMEFRAMES tf, const int lookback)
  {
   m_symbol   = symbol;
   m_tf       = tf;
   m_lookback = MathMax(2, lookback);
   return true;
  }

//+------------------------------------------------------------------+
bool CSmcStructure::IsSwingHigh(const MqlRates &rates[], const int i, const int lb) const
  {
   double h = rates[i].high;
   for(int k = 1; k <= lb; k++)
     {
      if(rates[i + k].high >= h)
         return false;
      if(rates[i - k].high > h)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
bool CSmcStructure::IsSwingLow(const MqlRates &rates[], const int i, const int lb) const
  {
   double l = rates[i].low;
   for(int k = 1; k <= lb; k++)
     {
      if(rates[i + k].low <= l)
         return false;
      if(rates[i - k].low < l)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
void CSmcStructure::AddSwing(const SMC_Swing &s)
  {
   ArrayResize(m_swings, m_swingCount + 1);
   // shift right to keep newest first
   for(int i = m_swingCount; i > 0; i--)
      m_swings[i] = m_swings[i - 1];
   m_swings[0] = s;
   m_swingCount++;
  }

//+------------------------------------------------------------------+
void CSmcStructure::ResetSwings()
  {
   ArrayResize(m_swings, 0);
   m_swingCount = 0;
  }

//+------------------------------------------------------------------+
//| Rebuild swings and evaluate the latest structure event           |
//+------------------------------------------------------------------+
bool CSmcStructure::Refresh(const int bars)
  {
   if(m_symbol == "" || m_tf == PERIOD_CURRENT)
      return false;

   int depth = (bars > 0 ? bars : InpStructureDepth);
   int need  = depth + m_lookback * 4 + 2;

   MqlRates rates[];
   if(!SmcCopyRates(m_symbol, m_tf, need, rates))
      return false;

   ResetSwings();

   // scan confirmed swings only (skip the newest m_lookback bars)
   int limit = MathMin(depth, ArraySize(rates) - m_lookback - 1);
   for(int i = m_lookback + 1; i <= limit; i++)
     {
      if(IsSwingHigh(rates, i, m_lookback))
        {
         SMC_Swing s;
         s.price = rates[i].high;
         s.time  = rates[i].time;
         s.bar   = i;
         s.type  = SWING_HIGH;
         AddSwing(s);
        }
      else if(IsSwingLow(rates, i, m_lookback))
        {
         SMC_Swing s;
         s.price = rates[i].low;
         s.time  = rates[i].time;
         s.bar   = i;
         s.type  = SWING_LOW;
         AddSwing(s);
        }
     }

   // newest swing high / low
   m_lastSwingHigh = 0.0;
   m_lastSwingLow  = 0.0;
   for(int i = 0; i < m_swingCount; i++)
     {
      if(m_swings[i].type == SWING_HIGH && m_lastSwingHigh == 0.0)
         m_lastSwingHigh = m_swings[i].price;
      if(m_swings[i].type == SWING_LOW && m_lastSwingLow == 0.0)
         m_lastSwingLow = m_swings[i].price;
      if(m_lastSwingHigh != 0.0 && m_lastSwingLow != 0.0)
         break;
     }

   //--- trend from swing sequence (HH/HL vs LH/LL) -----------------
   if(m_swingCount >= 4)
     {
      int hh = 0, hl = 0, lh = 0, ll = 0;
      double prevHigh = 0.0, prevLow = 0.0;
      bool   firstHigh = true, firstLow = true;

      // m_swings is newest-first, so compare while walking forward in time
      for(int i = m_swingCount - 1; i >= 0; i--)
        {
         if(m_swings[i].type == SWING_HIGH)
           {
            if(!firstHigh)
              {
               if(m_swings[i].price > prevHigh) hh++;
               else                             lh++;
              }
            prevHigh  = m_swings[i].price;
            firstHigh = false;
           }
         else if(m_swings[i].type == SWING_LOW)
           {
            if(!firstLow)
              {
               if(m_swings[i].price > prevLow) hl++;
               else                            ll++;
              }
            prevLow  = m_swings[i].price;
            firstLow = false;
           }
        }

      if(hh + hl > lh + ll + 1)      m_trend = SMC_TREND_BULL;
      else if(lh + ll > hh + hl + 1) m_trend = SMC_TREND_BEAR;
      else                           m_trend = SMC_TREND_NONE;
     }
   else
      m_trend = SMC_TREND_NONE;

   //--- detect BOS / CHoCH against the most recent closed bar ------
   m_lastEvent.valid = false;

   if(m_swingCount < 2)
      return true;

   // find the newest swing of each type
   double lastHigh = 0.0, lastLow = 0.0;
   datetime highTime = 0, lowTime = 0;
   for(int i = 0; i < m_swingCount; i++)
     {
      if(m_swings[i].type == SWING_HIGH && lastHigh == 0.0)
        { lastHigh = m_swings[i].price; highTime = m_swings[i].time; }
      if(m_swings[i].type == SWING_LOW && lastLow == 0.0)
        { lastLow  = m_swings[i].price; lowTime  = m_swings[i].time; }
      if(lastHigh != 0.0 && lastLow != 0.0)
         break;
     }

   double close1 = rates[1].close;

   bool brokeHigh = (lastHigh > 0.0 && close1 > lastHigh);
   bool brokeLow  = (lastLow  > 0.0 && close1 < lastLow);

   if(brokeHigh && brokeLow)
      return true; // ambiguous inside bar, ignore

   if(brokeHigh)
     {
      m_lastEvent.time  = rates[1].time;
      m_lastEvent.level = lastHigh;
      m_lastEvent.event = (m_trend == SMC_TREND_BEAR ? SMC_EVENT_CHOCH : SMC_EVENT_BOS);
      m_lastEvent.trend = SMC_TREND_BULL;
      m_lastEvent.valid = true;
      m_trend = SMC_TREND_BULL;
     }
   else if(brokeLow)
     {
      m_lastEvent.time  = rates[1].time;
      m_lastEvent.level = lastLow;
      m_lastEvent.event = (m_trend == SMC_TREND_BULL ? SMC_EVENT_CHOCH : SMC_EVENT_BOS);
      m_lastEvent.trend = SMC_TREND_BEAR;
      m_lastEvent.valid = true;
      m_trend = SMC_TREND_BEAR;
     }

   if(m_lastEvent.valid)
      m_lastEventTime = m_lastEvent.time;

   return true;
  }

//+------------------------------------------------------------------+
bool CSmcStructure::LastEvent(SMC_StructureEvent &out) const
  {
   out = m_lastEvent;
   return m_lastEvent.valid;
  }

//+------------------------------------------------------------------+
bool CSmcStructure::GetSwings(SMC_Swing &out[]) const
  {
   ArrayResize(out, m_swingCount);
   for(int i = 0; i < m_swingCount; i++)
      out[i] = m_swings[i];
   return (m_swingCount > 0);
  }

//+------------------------------------------------------------------+
//| How many bars ago the last structure event happened               |
//+------------------------------------------------------------------+
bool CSmcStructure::EventIsFresh(const int maxBarsAgo) const
  {
   if(!m_lastEvent.valid || (long)m_lastEventTime == 0)
      return false;

   int shift = iBarShift(m_symbol, m_tf, m_lastEventTime, false);
   return (shift >= 0 && shift <= maxBarsAgo);
  }

#endif // __SMC_STRUCTURE_MQH__
//+------------------------------------------------------------------+

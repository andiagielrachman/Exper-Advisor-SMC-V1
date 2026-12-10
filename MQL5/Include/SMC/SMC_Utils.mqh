//+------------------------------------------------------------------+
//|                                                    SMC_Utils.mqh |
//|                  Small helpers shared by all SMC modules         |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_UTILS_MQH__
#define __SMC_UTILS_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>

//+------------------------------------------------------------------+
//| Value of one point in price terms for a symbol                    |
//+------------------------------------------------------------------+
double SmcPoint(const string symbol)
  {
   return SymbolInfoDouble(symbol, SYMBOL_POINT);
  }

//+------------------------------------------------------------------+
//| Pip size (10 points on 3/5-digit quotes, else 1 point)            |
//+------------------------------------------------------------------+
double SmcPip(const string symbol)
  {
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double pt  = SmcPoint(symbol);
   if(digits == 3 || digits == 5)
      return pt * 10.0;
   return pt;
  }

//+------------------------------------------------------------------+
//| Cached indicator handles (ATR is requested on every tick)        |
//+------------------------------------------------------------------+
string   g_atrKeys[];
int      g_atrHandles[];

int SmcAtrHandle(const string symbol, const ENUM_TIMEFRAMES tf, const int period)
  {
   string key = StringFormat("%s|%d|%d", symbol, (int)tf, period);
   for(int i = 0; i < ArraySize(g_atrKeys); i++)
     {
      if(g_atrKeys[i] == key)
         return g_atrHandles[i];
     }

   int handle = iATR(symbol, tf, period);
   if(handle == INVALID_HANDLE)
     {
      PrintFormat("[SMC] iATR failed for %s", symbol);
      return INVALID_HANDLE;
     }

   int n = ArraySize(g_atrKeys);
   ArrayResize(g_atrKeys, n + 1);
   ArrayResize(g_atrHandles, n + 1);
   g_atrKeys[n]    = key;
   g_atrHandles[n] = handle;
   return handle;
  }

//+------------------------------------------------------------------+
void SmcReleaseAtrHandles(void)
  {
   for(int i = 0; i < ArraySize(g_atrHandles); i++)
     {
      if(g_atrHandles[i] != INVALID_HANDLE)
         IndicatorRelease(g_atrHandles[i]);
     }
   ArrayResize(g_atrKeys, 0);
   ArrayResize(g_atrHandles, 0);
  }

//+------------------------------------------------------------------+
//| ATR on a closed bar (Wilder approximation over N bars)            |
//+------------------------------------------------------------------+
double SmcAtr(const string symbol, const ENUM_TIMEFRAMES tf, const int period = 14, const int shift = 1)
  {
   int handle = SmcAtrHandle(symbol, tf, period);
   if(handle == INVALID_HANDLE)
      return 0.0;

   double buf[];
   if(CopyBuffer(handle, 0, shift, 1, buf) <= 0)
      return 0.0;

   return buf[0];
  }

//+------------------------------------------------------------------+
//| Round a price to the symbol's tick size                           |
//+------------------------------------------------------------------+
double SmcNormalizePrice(const string symbol, const double price)
  {
   double tick = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0.0)
      tick = SmcPoint(symbol);

   if(tick <= 0.0)
      return price;

   return MathRound(price / tick) * tick;
  }

//+------------------------------------------------------------------+
//| Convert a price distance to broker points                        |
//+------------------------------------------------------------------+
double SmcPriceToPoints(const string symbol, const double distance)
  {
   double pt = SmcPoint(symbol);
   if(pt <= 0.0)
      return 0.0;
   return MathAbs(distance) / pt;
  }

//+------------------------------------------------------------------+
//| True when spread (in points) is inside the configured limit      |
//+------------------------------------------------------------------+
double SmcSpreadPoints(const string symbol)
  {
   long spread = SymbolInfoInteger(symbol, SYMBOL_SPREAD);
   return (double)spread;
  }

//+------------------------------------------------------------------+
//| New bar detector                                                  |
//+------------------------------------------------------------------+
bool SmcIsNewBar(const string symbol, const ENUM_TIMEFRAMES tf, datetime &lastBarTime)
  {
   datetime t = (datetime)SeriesInfoInteger(symbol, tf, SERIES_LASTBAR_DATE);
   if((long)t == 0)
      return false;

   if((long)t != (long)lastBarTime)
     {
      lastBarTime = t;
      return true;
     }

   return false;
  }

//+------------------------------------------------------------------+
//| Copy the OHLC/time series for the requested bar count            |
//+------------------------------------------------------------------+
bool SmcCopyRates(const string symbol, const ENUM_TIMEFRAMES tf, const int count,
                  MqlRates &rates[])
  {
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(symbol, tf, 0, count, rates);
   if(copied < 30)
      return false;   // not enough history / data not synchronised yet
   return true;
  }

//+------------------------------------------------------------------+
//| Verbose logger respecting InpVerboseLog                          |
//+------------------------------------------------------------------+
void SmcLog(const string message)
  {
   if(InpVerboseLog)
      Print("[SMC] ", message);
  }

#endif // __SMC_UTILS_MQH__
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//|                                                   SMC_Types.mqh  |
//|                    Shared enumerations and structures for SMC    |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_TYPES_MQH__
#define __SMC_TYPES_MQH__

//--- some older terminal builds do not define DBL_MAX
#ifndef DBL_MAX
#define DBL_MAX 1.7976931348623158e308
#endif

//--- higher level trend classification
enum ENUM_SMC_TREND
  {
   SMC_TREND_NONE   = 0,   // Undefined / ranging
   SMC_TREND_BULL   = 1,   // Bullish structure (HH + HL)
   SMC_TREND_BEAR   = 2    // Bearish structure (LH + LL)
  };

//--- signal bias produced by the strategy
enum ENUM_SMC_SIGNAL
  {
   SMC_SIGNAL_NONE  = 0,
   SMC_SIGNAL_BUY   = 1,
   SMC_SIGNAL_SELL  = 2
  };

//--- which SMC entry concept triggered the trade
enum ENUM_SMC_SETUP
  {
   SMC_SETUP_NONE   = 0,
   SMC_SETUP_OB     = 1,   // Order Block retest
   SMC_SETUP_FVG    = 2,   // Fair Value Gap fill
   SMC_SETUP_BOTH   = 3    // OB and FVG overlapping (strongest)
  };

//+------------------------------------------------------------------+
//| Complete trade plan built from a signal                          |
//+------------------------------------------------------------------+
struct SMC_TradePlan
  {
   ENUM_SMC_SIGNAL  signal;
   ENUM_SMC_SETUP   setup;
   double           entry;        // limit price (OB/FVG edge)
   double           stopLoss;
   double           takeProfit;
   double           riskPoints;   // |entry - stop| in points
   double           rr;           // planned risk:reward
   string           reason;       // human readable
   bool             valid;
  };

//+------------------------------------------------------------------+
//| Per-symbol runtime state (multi-symbol support)                   |
//+------------------------------------------------------------------+
struct SMC_SymbolState
  {
   string           symbol;
   ENUM_TIMEFRAMES  timeframe;
   ENUM_SMC_TREND   trend;
   datetime         lastBarTime;
   datetime         lastTradeTime;
   bool             ready;
  };

#endif // __SMC_TYPES_MQH__
//+------------------------------------------------------------------+

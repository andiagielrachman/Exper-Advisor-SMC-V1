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

//--- swing point classification
enum ENUM_SWING_TYPE
  {
   SWING_NONE = 0,
   SWING_HIGH = 1,
   SWING_LOW  = 2
  };

//--- market structure events
enum ENUM_SMC_EVENT
  {
   SMC_EVENT_NONE = 0,
   SMC_EVENT_BOS  = 1,     // Break of Structure (trend continuation)
   SMC_EVENT_CHOCH= 2      // Change of Character (possible reversal)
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

//--- liquidity sweep classification
enum ENUM_SWEEP_SIDE
  {
   SWEEP_NONE = 0,
   SWEEP_HIGH = 1,         // swept a previous high (bearish intent)
   SWEEP_LOW  = 2          // swept a previous low (bullish intent)
  };

//+------------------------------------------------------------------+
//| A single confirmed swing point                                   |
//+------------------------------------------------------------------+
struct SMC_Swing
  {
   datetime time;
   double   price;
   int      bar;            // bar index (series) where the swing was confirmed
   ENUM_SWING_TYPE type;
  };

//+------------------------------------------------------------------+
//| Structure event (BOS / CHoCH)                                    |
//+------------------------------------------------------------------+
struct SMC_StructureEvent
  {
   datetime        time;
   double          level;   // broken swing level
   ENUM_SMC_EVENT  event;
   ENUM_SMC_TREND  trend;   // trend *after* the event
   bool            valid;
  };

//+------------------------------------------------------------------+
//| Order Block                                                    |
//+------------------------------------------------------------------+
struct SMC_OrderBlock
  {
   double   high;
   double   low;
   datetime time;
   bool     bullish;        // demand OB (last down candle before up move)
   bool     mitigated;      // already tapped after creation
   double   origin;         // close of the displacement candle
  };

//+------------------------------------------------------------------+
//| Fair Value Gap                                                 |
//+------------------------------------------------------------------+
struct SMC_Fvg
  {
   double   upper;
   double   lower;
   datetime time;
   bool     bullish;        // bullish FVG (support) / bearish FVG (resistance)
   bool     filled;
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

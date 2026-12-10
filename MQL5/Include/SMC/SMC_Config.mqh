//+------------------------------------------------------------------+
//|                                                   SMC_Config.mqh |
//|              Input parameters & runtime configuration            |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_CONFIG_MQH__
#define __SMC_CONFIG_MQH__

#include <SMC/SMC_Types.mqh>

//+------------------------------------------------------------------+
//| Take profit selection                                            |
//+------------------------------------------------------------------+
enum ENUM_TP_MODE
  {
   TP_FIXED_RR  = 0,       // Fixed risk:reward
   TP_LIQUIDITY = 1        // Next liquidity pool / swing
  };

//====================== SYMBOLS & TIMEFRAME ======================
input group           "=== Symbols ==="
input string          InpSymbols              = "XAUUSD,EURUSD,BTCUSD";   // Symbols (comma separated)
input ENUM_TIMEFRAMES InpSignalTF             = PERIOD_M15;               // Signal timeframe

input group           "=== Market Structure ==="
input int             InpSwingLookback        = 5;      // Bars each side to confirm a swing (>=2)
input int             InpStructureDepth       = 200;    // Bars scanned for BOS/CHoCH
input bool            InpRequireChoch         = true;   // Only trade after a CHoCH confirmation

input group           "=== Order Blocks & FVG ==="
input bool            InpUseOrderBlocks       = true;   // Detect order blocks
input bool            InpUseFvg               = true;   // Detect fair value gaps
input double          InpMinDisplacement      = 1.2;    // Min displacement (x ATR) to form OB/FVG
input int             InpMaxZoneAge           = 100;    // Max age of an OB/FVG in bars

input group           "=== Liquidity ==="
input bool            InpUseLiquiditySweep    = true;   // Require a liquidity sweep at the zone
input int             InpLiquidityLookback    = 40;     // Bars scanned for equal highs/lows

input group           "=== Risk Management ==="
input double          InpRiskPercent          = 1.0;    // Risk per trade (% of equity)
input double          InpMaxLot               = 5.0;    // Hard cap on lot size
input double          InpFixedLot             = 0.0;    // >0 = fixed lot, ignores risk %
input double          InpMinRR                = 2.0;    // Minimum reward:risk to accept a setup
input double          InpSlBufferAtr          = 0.35;   // Stop loss buffer beyond zone (x ATR)
input ENUM_TP_MODE    InpTpMode               = TP_LIQUIDITY; // Take profit target
input double          InpTpRR                 = 3.0;    // Fixed RR target (when TP_FIXED_RR)

input group           "=== Trade Management ==="
input bool            InpUseTrailing          = true;   // Trail stop once in profit
input double          InpTrailStartR          = 1.0;    // Start trailing at this R multiple
input double          InpTrailAtr             = 1.5;    // Trailing distance (x ATR)
input bool            InpBreakEvenAt1R        = true;   // Move SL to entry at 1R
input bool            InpCloseOnOppositeChoch = true;   // Close position on opposite CHoCH

input group           "=== Execution ==="
input long            InpMagic                = 20261210; // Magic number
input int             InpSlippagePoints       = 30;       // Max deviation (points)
input bool            InpUseLimitOrders       = true;     // Place pending limit at OB/FVG
input int             InpPendingExpiryHours   = 12;       // Cancel unfilled pending after N hours
input int             InpMaxOpenPositions     = 3;        // Max concurrent positions (all symbols)
input bool            InpOneTradePerSymbolDay = true;     // Limit to one trade per symbol per day
input bool            InpAllowNewTrades       = true;     // Master switch for entries

input group           "=== Sessions (server time) ==="
input bool            InpUseSessions          = true;
input int             InpLondonStart          = 7;   // London open (hour)
input int             InpLondonEnd            = 11;
input int             InpNewYorkStart         = 12;
input int             InpNewYorkEnd           = 16;
input bool            InpTradeFridayLastHour  = false; // Allow trades on Friday last hours

input group           "=== Filters ==="
input bool            InpUseSpreadFilter      = true;
input double          InpMaxSpreadPoints      = 50;   // Skip entry if spread wider
input bool            InpUseNewsFilter        = false; // Placeholder (manual news pause)

input group           "=== Alerts & Chart ==="
input bool            InpDrawZones            = true; // Draw OB/FVG rectangles
input bool            InpDrawStructure        = true; // Draw swing labels & lines
input bool            InpAlertPopup           = true;
input bool            InpAlertPush            = false;
input bool            InpAlertSound           = false;
input string          InpSoundFile            = "alert.wav";

input group           "=== Logging ==="
input bool            InpVerboseLog           = true;

//+------------------------------------------------------------------+
//| Parsed symbol list                                               |
//+------------------------------------------------------------------+
string  g_symbols[];
int     g_symbolCount = 0;

//+------------------------------------------------------------------+
//| Split a comma separated string into g_symbols[]                  |
//+------------------------------------------------------------------+
int ParseSymbolList(const string csv)
  {
   string parts[];
   int    n = StringSplit(csv, ',', parts);
   ArrayResize(g_symbols, 0);
   g_symbolCount = 0;

   for(int i = 0; i < n; i++)
     {
      string s = parts[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      if(s == "")
         continue;
      if(!SymbolSelect(s, true))
        {
         PrintFormat("[SMC] WARNING: symbol '%s' is unknown to the broker - skipped", s);
         continue;
        }
      ArrayResize(g_symbols, g_symbolCount + 1);
      g_symbols[g_symbolCount] = s;
      g_symbolCount++;
     }

   return g_symbolCount;
  }

//+------------------------------------------------------------------+
//| Quick check for the "trade this symbol" flag                     |
//+------------------------------------------------------------------+
class SMC_Config
  {
public:
   static bool IsSessionActive(const datetime serverTime);
   static bool IsFridayBlocked(const datetime serverTime);
   static int  HourOf(const datetime t) { MqlDateTime d; TimeToStruct(t, d); return d.hour; }
   static int  DayOfWeekOf(const datetime t) { MqlDateTime d; TimeToStruct(t, d); return d.day_of_week; }
  };

//+------------------------------------------------------------------+
//| True when the current server hour falls in a configured session  |
//+------------------------------------------------------------------+
bool SMC_Config::IsSessionActive(const datetime serverTime)
  {
   if(!InpUseSessions)
      return true;

   int h = HourOf(serverTime);
   if(h >= InpLondonStart && h < InpLondonEnd)
      return true;
   if(h >= InpNewYorkStart && h < InpNewYorkEnd)
      return true;

   return false;
  }

//+------------------------------------------------------------------+
//| Block entries on late Friday unless explicitly enabled           |
//+------------------------------------------------------------------+
bool SMC_Config::IsFridayBlocked(const datetime serverTime)
  {
   if(InpTradeFridayLastHour)
      return false;

   int dow = DayOfWeekOf(serverTime);
   if(dow != 5) // 5 = Friday
      return false;

   int h = HourOf(serverTime);
   return (h >= 20);
  }

#endif // __SMC_CONFIG_MQH__
//+------------------------------------------------------------------+

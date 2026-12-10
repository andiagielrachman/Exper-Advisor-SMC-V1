//+------------------------------------------------------------------+
//|                                        ExperAdvisorSMC_V1.mq5    |
//|                    Exper-Advisor-SMC-V1  (MQL5 Expert Advisor)   |
//|                                                                  |
//|  Smart Money Concepts strategy: market structure (BOS/CHoCH),    |
//|  order blocks, fair value gaps, liquidity sweeps, confluence     |
//|  based entries with ATR risk management.                          |
//|                                                                  |
//|  Attach to ANY chart. Symbols are taken from the InpSymbols      |
//|  input (comma separated) so the EA can trade several markets.    |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"
#property link      "https://github.com/andiagielrachman/Exper-Advisor-SMC-V1"
#property version   "1.00"
#property description "Smart Money Concepts Expert Advisor: BOS/CHoCH, Order Blocks, FVG, liquidity sweeps."

#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Utils.mqh>
#include <SMC/SMC_Strategy.mqh>
#include <SMC/SMC_Trade.mqh>
#include <SMC/SMC_Alerts.mqh>
#include <SMC/SMC_ChartDraw.mqh>

//--- globals -------------------------------------------------------
CSmcStrategy    g_strategies[];
CSmcTrade       g_trade;
CSmcChartDraw    g_draw;
SMC_SymbolState g_states[];
bool            g_initialised = false;
bool            g_tradingAllowed = true;

//+------------------------------------------------------------------+
//| Initialise one strategy per configured symbol                    |
//+------------------------------------------------------------------+
bool InitSymbols(void)
  {
   if(ParseSymbolList(InpSymbols) <= 0)
     {
      Print("[SMC] ERROR: no valid symbols in InpSymbols");
      return false;
     }

   ArrayResize(g_strategies, g_symbolCount);
   ArrayResize(g_states, g_symbolCount);

   for(int i = 0; i < g_symbolCount; i++)
     {
      string sym = g_symbols[i];
      if(!g_strategies[i].Init(sym, InpSignalTF))
        {
         PrintFormat("[SMC] ERROR: failed to init strategy for %s", sym);
         return false;
        }

      g_states[i].symbol       = sym;
      g_states[i].timeframe    = InpSignalTF;
      g_states[i].trend        = SMC_TREND_NONE;
      g_states[i].lastBarTime  = 0;
      g_states[i].lastTradeTime= 0;
      g_states[i].ready        = true;
     }

   PrintFormat("[SMC] Initialised %d symbol(s): %s", g_symbolCount, InpSymbols);
   return true;
  }

//+------------------------------------------------------------------+
//| Process one symbol: refresh data, check signal, manage positions |
//+------------------------------------------------------------------+
void ProcessSymbol(const int index)
  {
   string sym = g_states[index].symbol;

   if(!g_strategies[index].Refresh())
      return;

   // structure flip -> protective close
   if(InpCloseOnOppositeChoch)
     {
      SMC_StructureEvent ev;
      if(g_strategies[index].Structure().LastEvent(ev) && ev.event == SMC_EVENT_CHOCH)
         g_trade.CloseAllOnOppositeSignal(sym, ev.trend);
     }

   if(!InpAllowNewTrades || !g_tradingAllowed)
      return;

   if(g_trade.CountPositions() >= InpMaxOpenPositions)
      return;

   if(g_trade.HasPosition(sym))
      return;

   if(InpOneTradePerSymbolDay && g_trade.HasTradedToday(sym))
      return;

   if(InpUseSpreadFilter && SmcSpreadPoints(sym) > InpMaxSpreadPoints)
     {
      SmcLog(StringFormat("%s: spread %.0f > limit, skip", sym, SmcSpreadPoints(sym)));
      return;
     }

   SMC_TradePlan plan;
   if(!g_strategies[index].Evaluate(plan))
      return;

   string comment = "";
   if(g_trade.OpenFromPlan(sym, InpSignalTF, plan, comment))
     {
      g_states[index].lastTradeTime = TimeCurrent();
      SmcAlert(sym, plan);
      SmcLog(comment);
     }
   else if(comment != "")
      SmcLog(StringFormat("%s: plan rejected - %s", sym, comment));
  }

//+------------------------------------------------------------------+
//| Update visual zones for the chart symbol                         |
//+------------------------------------------------------------------+
void UpdateChart(void)
  {
   if(!InpDrawZones && !InpDrawStructure)
      return;

   for(int i = 0; i < g_symbolCount; i++)
     {
      if(g_states[i].symbol != _Symbol)
         continue;

      CSmcStrategy *s = GetPointer(g_strategies[i]);

      SMC_OrderBlock obs[];
      SMC_Fvg        fvgs[];
      SMC_Swing      swings[];
      SMC_StructureEvent ev;

      s->Zones().GetOrderBlocks(obs);
      s->Zones().GetFvgs(fvgs);
      s->Structure().GetSwings(swings);
      s->Structure().LastEvent(ev);

      g_draw.DrawZones(_Symbol, InpSignalTF, obs, fvgs);
      g_draw.DrawStructure(_Symbol, InpSignalTF, swings, ev);
     }
  }

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   Print("[SMC] =========================================");
   PrintFormat("[SMC] Exper-Advisor-SMC-V1 starting | TF %s", EnumToString(InpSignalTF));
   Print("[SMC] =========================================");

   if(!MQLInfoInteger(MQL_TESTER))
     {
      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
        {
         Print("[SMC] WARNING: AutoTrading is disabled in the terminal");
         g_tradingAllowed = false;
        }
     }

   if(!InitSymbols())
      return INIT_PARAMETERS_INCORRECT;

   if(!g_trade.Init())
      return INIT_FAILED;

   g_initialised = true;
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_draw.Clear();
   SmcReleaseAtrHandles();
   PrintFormat("[SMC] stopped (reason %d)", reason);
  }

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   if(!g_initialised)
      return;

   //------------ position housekeeping every tick -----------------
   g_trade.ManageOpenPositions();
   g_trade.DeleteExpiredPendings();

   //------------ signal logic on new closed bar, per symbol -------
   bool anyNewBar = false;
   for(int i = 0; i < g_symbolCount; i++)
     {
      if(SmcIsNewBar(g_states[i].symbol, InpSignalTF, g_states[i].lastBarTime))
         anyNewBar = true;
     }

   if(!anyNewBar)
      return;

   if(SMC_Config::IsFridayBlocked(TimeCurrent()))
     {
      SmcLog("Friday late session - no new entries");
      return;
     }

   if(!SMC_Config::IsSessionActive(TimeCurrent()))
     {
      SmcLog("Outside configured sessions - no new entries");
      return;
     }

   for(int i = 0; i < g_symbolCount; i++)
      ProcessSymbol(i);

   UpdateChart();
  }

//+------------------------------------------------------------------+
//| Tester optimisation criterion                                     |
//+------------------------------------------------------------------+
double OnTester(void)
  {
   double profit  = TesterStatistics(STAT_PROFIT);
   double dd      = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   double trades  = TesterStatistics(STAT_TRADES);

   if(trades < 20 || dd <= 0.0)
      return 0.0;

   // profit factor weighted by draw-down and trade count
   return profit / dd * MathMin(1.0, trades / 100.0);
  }
//+------------------------------------------------------------------+

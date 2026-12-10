//+------------------------------------------------------------------+
//|                                                    SMC_Alerts.mqh|
//|              Popup / push / sound notifications for signals      |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_ALERTS_MQH__
#define __SMC_ALERTS_MQH__

#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Types.mqh>

//+------------------------------------------------------------------+
void SmcAlert(const string symbol, const SMC_TradePlan &plan)
  {
   string dir    = (plan.signal == SMC_SIGNAL_BUY ? "BUY" : "SELL");
   int    digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   string msg = StringFormat("[SMC] %s %s | entry %s SL %s TP %s | %s",
                             symbol, dir,
                             DoubleToString(plan.entry, digits),
                             DoubleToString(plan.stopLoss, digits),
                             DoubleToString(plan.takeProfit, digits),
                             plan.reason);

   if(InpAlertPopup)
      Alert(msg);
   else
      Print(msg);

   if(InpAlertPush)
      SendNotification(msg);

   if(InpAlertSound)
      PlaySound(InpSoundFile);
  }

#endif // __SMC_ALERTS_MQH__
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//|                                                      SMC_Risk.mqh|
//|           Position sizing, lot normalisation and risk checks     |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_RISK_MQH__
#define __SMC_RISK_MQH__

#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>

//+------------------------------------------------------------------+
class CSmcRisk
  {
public:
   static double MoneyRiskPerLot(const string symbol, const double stopDistance);
   static double CalcLot(const string symbol, const double stopDistance, const double riskPercent);
   static double NormalizeLot(const string symbol, const double lots);
   static double MaxLotByMargin(const string symbol, const double price, const ENUM_ORDER_TYPE type);
   static bool   ValidateStops(const string symbol, const ENUM_ORDER_TYPE type,
                               const double entry, const double sl, const double tp);
   static double AccountEquity(void) { return AccountInfoDouble(ACCOUNT_EQUITY); }
  };

//+------------------------------------------------------------------+
//| Loss in account currency for 1 lot over the given price distance |
//+------------------------------------------------------------------+
double CSmcRisk::MoneyRiskPerLot(const string symbol, const double stopDistance)
  {
   double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

   if(tickSize <= 0.0 || tickValue <= 0.0)
      return 0.0;

   return (stopDistance / tickSize) * tickValue;
  }

//+------------------------------------------------------------------+
//| Position size from risk % — falls back to fixed lot when set     |
//+------------------------------------------------------------------+
double CSmcRisk::CalcLot(const string symbol, const double stopDistance, const double riskPercent)
  {
   if(InpFixedLot > 0.0)
      return NormalizeLot(symbol, MathMin(InpFixedLot, InpMaxLot));

   if(stopDistance <= 0.0)
      return 0.0;

   double riskMoney = AccountEquity() * (riskPercent / 100.0);
   double perLot    = MoneyRiskPerLot(symbol, stopDistance);
   if(perLot <= 0.0)
      return 0.0;

   double lots = riskMoney / perLot;
   lots = NormalizeLot(symbol, lots);

   if(lots > InpMaxLot)
      lots = NormalizeLot(symbol, InpMaxLot);

   return lots;
  }

//+------------------------------------------------------------------+
//| Snap a lot size to the broker's step, min and max constraints    |
//+------------------------------------------------------------------+
double CSmcRisk::NormalizeLot(const string symbol, const double lots)
  {
   double minLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);

   if(stepLot <= 0.0)
      stepLot = 0.01;

   double result = MathFloor(lots / stepLot) * stepLot;
   result = MathMax(result, minLot);
   result = MathMin(result, maxLot);

   // round to the step's decimals to avoid float noise
   int digits = 2;
   if(stepLot >= 1.0)       digits = 0;
   else if(stepLot >= 0.1)  digits = 1;
   else if(stepLot >= 0.01) digits = 2;
   else                     digits = 3;

   return NormalizeDouble(result, digits);
  }

//+------------------------------------------------------------------+
//| Largest lot the free margin allows for one position              |
//+------------------------------------------------------------------+
double CSmcRisk::MaxLotByMargin(const string symbol, const double price, const ENUM_ORDER_TYPE type)
  {
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(freeMargin <= 0.0 || price <= 0.0)
      return 0.0;

   double marginPerLot = 0.0;
   ENUM_ORDER_TYPE t = ORDER_TYPE_BUY;
   if(type == ORDER_TYPE_SELL || type == ORDER_TYPE_SELL_LIMIT || type == ORDER_TYPE_SELL_STOP)
      t = ORDER_TYPE_SELL;

   if(!OrderCalcMargin(t, symbol, 1.0, price, marginPerLot))
      return 0.0;

   if(marginPerLot <= 0.0)
      return 0.0;

   return NormalizeLot(symbol, freeMargin / marginPerLot);
  }

//+------------------------------------------------------------------+
//| Respect broker stop level & freeze level                         |
//+------------------------------------------------------------------+
bool CSmcRisk::ValidateStops(const string symbol, const ENUM_ORDER_TYPE type,
                             const double entry, const double sl, const double tp)
  {
   if(entry <= 0.0 || sl <= 0.0)
      return false;

   long   stopLevel = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double pt        = SmcPoint(symbol);
   double minDist   = (double)stopLevel * pt;

   if(minDist <= 0.0)
      minDist = 2.0 * pt;   // fallback: 2 points

   double slDist = MathAbs(entry - sl);
   if(slDist < minDist)
      return false;

   if(tp > 0.0 && MathAbs(tp - entry) < minDist)
      return false;

   // direction sanity
   bool isBuy = (type == ORDER_TYPE_BUY || type == ORDER_TYPE_BUY_LIMIT);
   if(isBuy)
     {
      if(sl >= entry) return false;
      if(tp > 0.0 && tp <= entry) return false;
     }
   else
     {
      if(sl <= entry) return false;
      if(tp > 0.0 && tp >= entry) return false;
     }

   return true;
  }

#endif // __SMC_RISK_MQH__
//+------------------------------------------------------------------+

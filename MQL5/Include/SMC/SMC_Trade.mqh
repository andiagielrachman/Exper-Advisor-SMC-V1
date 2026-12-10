//+------------------------------------------------------------------+
//|                                                     SMC_Trade.mqh |
//|       Order execution, position management and trade tracking    |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_TRADE_MQH__
#define __SMC_TRADE_MQH__

#include <Trade/Trade.mqh>
#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Utils.mqh>
#include <SMC/SMC_Risk.mqh>

//+------------------------------------------------------------------+
class CSmcTrade
  {
private:
   CTrade           m_trade;
   string           m_magicStr;

public:
                     CSmcTrade(void);
                    ~CSmcTrade(void) {}

   bool              Init(void);

   int               CountPositions(void) const;
   int               CountPositions(const string symbol) const;
   bool              HasPosition(const string symbol) const;

   bool              HasTradedToday(const string symbol) const;

   bool              OpenFromPlan(const string symbol, const ENUM_TIMEFRAMES tf,
                                 const SMC_TradePlan &plan, string &comment);

   void              ManageOpenPositions(void);
   void              CloseAllOnOppositeSignal(const string symbol, const ENUM_SMC_TREND trend);

   void              DeleteExpiredPendings(void);
   void              DeletePendingsFor(const string symbol);
  };

//+------------------------------------------------------------------+
CSmcTrade::CSmcTrade(void)
  {
   m_magicStr = "";
  }

//+------------------------------------------------------------------+
bool CSmcTrade::Init(void)
  {
   m_trade.SetExpertMagicNumber(InpMagic);
   m_trade.SetDeviationInPoints(InpSlippagePoints);
   m_trade.SetTypeFillingBySymbol(_Symbol);
   m_magicStr = IntegerToString(InpMagic);
   return true;
  }

//+------------------------------------------------------------------+
//| Positions with our magic number                                   |
//+------------------------------------------------------------------+
int CSmcTrade::CountPositions(void) const
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      count++;
     }
   return count;
  }

//+------------------------------------------------------------------+
int CSmcTrade::CountPositions(const string symbol) const
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;
      count++;
     }
   return count;
  }

//+------------------------------------------------------------------+
bool CSmcTrade::HasPosition(const string symbol) const
  {
   return CountPositions(symbol) > 0;
  }

//+------------------------------------------------------------------+
//| One trade per symbol per day limit                                |
//+------------------------------------------------------------------+
bool CSmcTrade::HasTradedToday(const string symbol) const
  {
   datetime startOfDay = (datetime)(TimeCurrent() - (TimeCurrent() % 86400));

   // history must be selected before querying closed deals
   HistorySelect(startOfDay, TimeCurrent() + 60);

   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0)
         continue;
      if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagic)
         continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != symbol)
         continue;
      if(HistoryDealGetInteger(ticket, DEAL_ENTRY) != DEAL_ENTRY_IN)
         continue;
      datetime t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if(t >= startOfDay)
         return true;
     }
   // also look at currently open positions opened today
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;
      datetime t = (datetime)PositionGetInteger(POSITION_TIME);
      if(t >= startOfDay)
         return true;
     }

   return false;
  }

//+------------------------------------------------------------------+
//| A position is considered partially closed once a deal with this   |
//| position id was already booked as an "out by" deal.               |
//+------------------------------------------------------------------+
bool CSmcTrade::AlreadyPartiallyClosed(const ulong ticket) const
  {
   if(ticket == 0)
      return false;

   if(!HistorySelectByPosition(ticket))
      return false;

   int deals = HistoryDealsTotal();
   int outs  = 0;

   for(int i = 0; i < deals; i++)
     {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0)
         continue;
      if(HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_OUT ||
         HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_OUT_BY)
         outs++;
     }

   // the position is still open, so any OUT deal means a partial close
   return (outs > 0);
  }

//+------------------------------------------------------------------+
//| Execute a validated plan (limit or market)                        |
//+------------------------------------------------------------------+
bool CSmcTrade::OpenFromPlan(const string symbol, const ENUM_TIMEFRAMES tf,
                             const SMC_TradePlan &plan, string &comment)
  {
   comment = "";

   if(!plan.valid || plan.signal == SMC_SIGNAL_NONE)
      return false;

   m_trade.SetTypeFillingBySymbol(symbol);

   double riskDist = MathAbs(plan.entry - plan.stopLoss);
   double lots     = CSmcRisk::CalcLot(symbol, riskDist, InpRiskPercent);
   if(lots <= 0.0)
     {
      comment = "lot size is zero";
      return false;
     }

   double maxMarginLots = CSmcRisk::MaxLotByMargin(symbol, plan.entry,
                             (plan.signal == SMC_SIGNAL_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL));
   if(maxMarginLots > 0.0 && lots > maxMarginLots)
      lots = maxMarginLots;

   if(lots <= 0.0)
     {
      comment = "insufficient margin";
      return false;
     }

   double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
   int    digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   string label  = StringFormat("SMC %s TP%.1fR", (plan.signal == SMC_SIGNAL_BUY ? "BUY" : "SELL"), plan.rr);

   bool ok = false;
   datetime expiry = TimeCurrent() + InpPendingExpiryHours * 3600;

   if(InpUseLimitOrders)
     {
      // skip if price already ran through the limit level
      if(plan.signal == SMC_SIGNAL_BUY && plan.entry >= ask)
        {
         comment = "entry above market for a buy limit";
         return false;
        }
      if(plan.signal == SMC_SIGNAL_SELL && plan.entry <= bid)
        {
         comment = "entry below market for a sell limit";
         return false;
        }

      if(plan.signal == SMC_SIGNAL_BUY)
         ok = m_trade.BuyLimit(lots, plan.entry, symbol, plan.stopLoss, plan.takeProfit,
                               ORDER_TIME_SPECIFIED, expiry, label);
      else
         ok = m_trade.SellLimit(lots, plan.entry, symbol, plan.stopLoss, plan.takeProfit,
                                ORDER_TIME_SPECIFIED, expiry, label);
     }
   else
     {
      if(plan.signal == SMC_SIGNAL_BUY)
         ok = m_trade.Buy(lots, symbol, 0.0, plan.stopLoss, plan.takeProfit, label);
      else
         ok = m_trade.Sell(lots, symbol, 0.0, plan.stopLoss, plan.takeProfit, label);
     }

   if(!ok)
     {
      comment = StringFormat("order failed: %d %s", m_trade.ResultRetcode(),
                                              m_trade.ResultRetcodeDescription());
      return false;
     }

   comment = StringFormat("%s %s %.2f lots @ %s | %s",
                          (plan.signal == SMC_SIGNAL_BUY ? "BUY" : "SELL"),
                          symbol, lots, DoubleToString(plan.entry, digits), plan.reason);
   return true;
  }

//+------------------------------------------------------------------+
//| Trailing stop, break-even and generic housekeeping                |
//+------------------------------------------------------------------+
void CSmcTrade::ManageOpenPositions(void)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      string symbol = PositionGetString(POSITION_SYMBOL);
      long   type   = PositionGetInteger(POSITION_TYPE);
      double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl     = PositionGetDouble(POSITION_SL);
      double tp     = PositionGetDouble(POSITION_TP);
      double price  = PositionGetDouble(POSITION_PRICE_CURRENT);

      double atr = SmcAtr(symbol, InpSignalTF, 14, 1);
      if(atr <= 0.0)
         continue;

      bool   isBuy = (type == POSITION_TYPE_BUY);
      double risk  = (sl != 0.0 ? MathAbs(entry - sl) : atr);
      if(risk <= 0.0)
         continue;

      double profitDist = (isBuy ? price - entry : entry - price);
      double rMultiple  = profitDist / risk;

      // break-even at +1R
      if(InpBreakEvenAt1R && rMultiple >= InpTrailStartR)
        {
         double be = SmcNormalizePrice(symbol, entry);
         bool needBE = (isBuy ? (sl < be) : (sl > be || sl == 0.0));
         if(needBE && CSmcRisk::ValidateStops(symbol,
                     (isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL), entry, be, tp))
           {
            if(m_trade.PositionModify(ticket, be, tp))
               SmcLog(StringFormat("%s: SL moved to break-even", symbol));
           }
        }

      // partial profit at +1R
      if(InpUsePartialClose && rMultiple >= 1.0 && !AlreadyPartiallyClosed(ticket))
        {
         double volume = PositionGetDouble(POSITION_VOLUME);
         double minLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
         double step   = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
         double part   = CSmcRisk::NormalizeLot(symbol, volume * (InpPartialPercent / 100.0));

         if(step <= 0.0)
            step = 0.01;

         if(part >= minLot && (volume - part) >= minLot &&
            MathAbs(volume - part - MathRound((volume - part) / step) * step) < step * 0.5)
           {
            if(m_trade.PositionClosePartial(ticket, part))
               SmcLog(StringFormat("%s: partial close %.2f lots at 1R", symbol, part));
           }
        }

      // ATR trailing
      if(InpUseTrailing && rMultiple >= InpTrailStartR)
        {
         double newSl = (isBuy ? price - atr * InpTrailAtr : price + atr * InpTrailAtr);
         newSl = SmcNormalizePrice(symbol, newSl);

         bool improve = (isBuy ? (sl == 0.0 || newSl > sl + SmcPoint(symbol) * 5)
                               : (sl == 0.0 || newSl < sl - SmcPoint(symbol) * 5));

         if(improve && CSmcRisk::ValidateStops(symbol,
                (isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL), price, newSl, tp))
           {
            if(m_trade.PositionModify(ticket, newSl, tp))
               SmcLog(StringFormat("%s: trailing SL -> %s", symbol,
                                   DoubleToString(newSl, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS))));
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Close positions of a symbol when structure flips                  |
//+------------------------------------------------------------------+
void CSmcTrade::CloseAllOnOppositeSignal(const string symbol, const ENUM_SMC_TREND trend)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol)
         continue;

      long type = PositionGetInteger(POSITION_TYPE);
      bool closeIt = ((trend == SMC_TREND_BEAR && type == POSITION_TYPE_BUY) ||
                      (trend == SMC_TREND_BULL && type == POSITION_TYPE_SELL));

      if(closeIt)
        {
         if(m_trade.PositionClose(ticket))
            SmcLog(StringFormat("%s: position closed on opposite CHoCH", symbol));
        }
     }
  }

//+------------------------------------------------------------------+
//| Expire stale pending orders                                       |
//+------------------------------------------------------------------+
void CSmcTrade::DeleteExpiredPendings(void)
  {
   datetime now = TimeCurrent();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0)
         continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic)
         continue;

      datetime setup = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(now - setup > InpPendingExpiryHours * 3600)
        {
         if(m_trade.OrderDelete(ticket))
            SmcLog(StringFormat("pending #%s expired and deleted", IntegerToString((long)ticket)));
        }
     }
  }

//+------------------------------------------------------------------+
void CSmcTrade::DeletePendingsFor(const string symbol)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0)
         continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic)
         continue;
      if(OrderGetString(ORDER_SYMBOL) != symbol)
         continue;
      m_trade.OrderDelete(ticket);
     }
  }

#endif // __SMC_TRADE_MQH__
//+------------------------------------------------------------------+

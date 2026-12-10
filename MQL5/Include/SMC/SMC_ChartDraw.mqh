//+------------------------------------------------------------------+
//|                                               SMC_ChartDraw.mqh  |
//|  Chart visualisation mirroring "Smart Money Concepts [LuxAlgo]"   |
//|  (c) LuxAlgo, CC BY-NC-SA 4.0                                     |
//+------------------------------------------------------------------+
#property copyright "Port of Smart Money Concepts [LuxAlgo] (c) LuxAlgo, CC BY-NC-SA 4.0"

#ifndef __SMC_CHARTDRAW_MQH__
#define __SMC_CHARTDRAW_MQH__

#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Utils.mqh>
#include <SMC/SMC_LuxAlgo.mqh>

#define SMC_OBJ_PREFIX "SMC_"

//+------------------------------------------------------------------+
class CSmcChartDraw
  {
private:
   void              DeleteByPrefix(const string prefix);
   void              DrawZoneRect(const string name, const datetime left, const datetime right,
                                  const double top, const double bottom,
                                  const color clr, const bool filled, const ENUM_LINE_STYLE style);

public:
                     CSmcChartDraw(void) {}
                    ~CSmcChartDraw(void) {}

   void              Clear(void);
   void              Redraw(const string symbol, const ENUM_TIMEFRAMES tf, CSmcLuxAlgo *smc);
  };

//+------------------------------------------------------------------+
void CSmcChartDraw::DeleteByPrefix(const string prefix)
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string name = ObjectName(0, i, -1, -1);
      if(StringFind(name, prefix) == 0)
         ObjectDelete(0, name);
     }
  }

//+------------------------------------------------------------------+
void CSmcChartDraw::Clear(void)
  {
   DeleteByPrefix(SMC_OBJ_PREFIX);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
void CSmcChartDraw::DrawZoneRect(const string name, const datetime left, const datetime right,
                                 const double top, const double bottom,
                                 const color clr, const bool filled, const ENUM_LINE_STYLE style)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, left, top, right, bottom))
         return;
     }
   else
     {
      ObjectMove(0, name, 0, left, top);
      ObjectMove(0, name, 1, right, bottom);
     }

   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetInteger(0, name, OBJPROP_FILL, filled);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
  }

//+------------------------------------------------------------------+
//| Full redraw for the chart symbol/timeframe                       |
//+------------------------------------------------------------------+
void CSmcChartDraw::Redraw(const string symbol, const ENUM_TIMEFRAMES tf, CSmcLuxAlgo *smc)
  {
   if(smc == NULL)
      return;
   if(symbol != _Symbol || tf != (ENUM_TIMEFRAMES)Period())
      return;

   DeleteByPrefix(SMC_OBJ_PREFIX);

   datetime rightEdge = TimeCurrent() + PeriodSeconds(tf) * 15;

   //---------------- order blocks --------------------------------
   if(InpDrawZones && InpLuxUseOrderBlocks)
     {
      LuxOrderBlock obs[];

      if(InpLuxUseInternalOb && smc.GetInternalOrderBlocks(obs))
        {
         int n = MathMin(ArraySize(obs), InpLuxMaxInternalOb);
         for(int i = 0; i < n; i++)
           {
            string name = StringFormat("%sIOB_%d", SMC_OBJ_PREFIX, i);
            color  clr  = (obs[i].bias == LUX_BULLISH ? InpColorInternalBullOb : InpColorInternalBearOb);
            DrawZoneRect(name, obs[i].barTime, rightEdge, obs[i].barHigh, obs[i].barLow,
                         clr, true, STYLE_SOLID);
            ObjectSetString(0, name, OBJPROP_TOOLTIP,
                            (obs[i].bias == LUX_BULLISH ? "Internal Bullish OB" : "Internal Bearish OB"));
           }
        }

      if(InpLuxUseSwingOb && smc.GetSwingOrderBlocks(obs))
        {
         int n = MathMin(ArraySize(obs), InpLuxMaxSwingOb);
         for(int i = 0; i < n; i++)
           {
            string name = StringFormat("%sSOB_%d", SMC_OBJ_PREFIX, i);
            color  clr  = (obs[i].bias == LUX_BULLISH ? InpColorSwingBullOb : InpColorSwingBearOb);
            DrawZoneRect(name, obs[i].barTime, rightEdge, obs[i].barHigh, obs[i].barLow,
                         clr, true, STYLE_SOLID);
            ObjectSetString(0, name, OBJPROP_TOOLTIP,
                            (obs[i].bias == LUX_BULLISH ? "Swing Bullish OB" : "Swing Bearish OB"));
           }
        }
     }

   //---------------- fair value gaps -----------------------------
   if(InpDrawZones && InpLuxUseFvg)
     {
      LuxFvg gaps[];
      if(smc.GetFvgs(gaps))
        {
         int n = MathMin(ArraySize(gaps), 30);
         for(int i = 0; i < n; i++)
           {
            string name = StringFormat("%sFVG_%d", SMC_OBJ_PREFIX, i);
            color  clr  = (gaps[i].bias == LUX_BULLISH ? InpColorBullFvg : InpColorBearFvg);
            DrawZoneRect(name, gaps[i].time, rightEdge, gaps[i].top, gaps[i].bottom,
                         clr, false, STYLE_DOT);
            ObjectSetString(0, name, OBJPROP_TOOLTIP,
                            (gaps[i].bias == LUX_BULLISH ? "Bullish FVG" : "Bearish FVG"));
           }
        }
     }

   //---------------- strong / weak high & low --------------------
   if(InpDrawStructure && smc.StrongHigh() > 0.0 && smc.StrongLow() > 0.0)
     {
      bool swingBear = (smc.SwingTrend() == LUX_BEARISH);
      bool swingBull = (smc.SwingTrend() == LUX_BULLISH);

      string topName = SMC_OBJ_PREFIX + "STRONG_HIGH";
      string botName = SMC_OBJ_PREFIX + "STRONG_LOW";

      if(ObjectCreate(0, topName, OBJ_TREND, 0, TimeCurrent() - PeriodSeconds(tf) * 60,
                      smc.StrongHigh(), rightEdge, smc.StrongHigh()))
        {
         ObjectSetInteger(0, topName, OBJPROP_COLOR, InpColorBearStructure);
         ObjectSetInteger(0, topName, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, topName, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, topName, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, topName, OBJPROP_TOOLTIP, (swingBear ? "Strong High" : "Weak High"));
        }

      if(ObjectCreate(0, botName, OBJ_TREND, 0, TimeCurrent() - PeriodSeconds(tf) * 60,
                      smc.StrongLow(), rightEdge, smc.StrongLow()))
        {
         ObjectSetInteger(0, botName, OBJPROP_COLOR, InpColorBullStructure);
         ObjectSetInteger(0, botName, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, botName, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, botName, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, botName, OBJPROP_TOOLTIP, (swingBull ? "Strong Low" : "Weak Low"));
        }

      //---------------- premium / discount ----------------------
      if(InpDrawPremiumDiscount && smc.Equilibrium() > 0.0)
        {
         DrawZoneRect(SMC_OBJ_PREFIX + "PREM", TimeCurrent() - PeriodSeconds(tf) * 60, rightEdge,
                      smc.StrongHigh(), smc.PremiumTop(), InpColorPremium, true, STYLE_SOLID);
         DrawZoneRect(SMC_OBJ_PREFIX + "DISC", TimeCurrent() - PeriodSeconds(tf) * 60, rightEdge,
                      smc.DiscountBottom(), smc.StrongLow(), InpColorDiscount, true, STYLE_SOLID);

         string eqName = SMC_OBJ_PREFIX + "EQ";
         if(ObjectCreate(0, eqName, OBJ_TREND, 0, TimeCurrent() - PeriodSeconds(tf) * 60,
                         smc.Equilibrium(), rightEdge, smc.Equilibrium()))
           {
            ObjectSetInteger(0, eqName, OBJPROP_COLOR, clrGray);
            ObjectSetInteger(0, eqName, OBJPROP_STYLE, STYLE_DASHDOT);
            ObjectSetInteger(0, eqName, OBJPROP_RAY_RIGHT, false);
            ObjectSetInteger(0, eqName, OBJPROP_SELECTABLE, false);
            ObjectSetString(0, eqName, OBJPROP_TOOLTIP, "Equilibrium");
           }
        }
     }

   //---------------- last structure event -----------------------
   if(InpDrawStructure)
     {
      LuxEvent ev;
      if(smc.LastEvent(ev, false))
        {
         string name = SMC_OBJ_PREFIX + "EVENT";
         datetime left = ev.time - PeriodSeconds(tf) * 30;
         if(ObjectCreate(0, name, OBJ_TREND, 0, left, ev.level, ev.time, ev.level))
           {
            ObjectSetInteger(0, name, OBJPROP_COLOR,
                             (ev.bias == LUX_BULLISH ? InpColorBullStructure : InpColorBearStructure));
            ObjectSetInteger(0, name, OBJPROP_STYLE,
                             (ev.isChoch ? STYLE_DASH : STYLE_SOLID));
            ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
            ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
            ObjectSetString(0, name, OBJPROP_TOOLTIP, (ev.isChoch ? "CHoCH" : "BOS"));
           }
        }
     }

   ChartRedraw(0);
  }

#endif // __SMC_CHARTDRAW_MQH__
//+------------------------------------------------------------------+

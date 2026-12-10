//+------------------------------------------------------------------+
//|                                               SMC_ChartDraw.mqh  |
//|          Visualisation of swings, structure, OB and FVG zones    |
//|                              Exper-Advisor-SMC-V1                |
//+------------------------------------------------------------------+
#property copyright "Exper-Advisor-SMC-V1"

#ifndef __SMC_CHARTDRAW_MQH__
#define __SMC_CHARTDRAW_MQH__

#include <SMC/SMC_Config.mqh>
#include <SMC/SMC_Types.mqh>
#include <SMC/SMC_Utils.mqh>

#define SMC_OBJ_PREFIX "SMC_"

//+------------------------------------------------------------------+
class CSmcChartDraw
  {
private:
   string           m_prefix;
   void             DeleteByPrefix(const string prefix);

public:
                     CSmcChartDraw(void) { m_prefix = SMC_OBJ_PREFIX; }
                    ~CSmcChartDraw(void) {}

   void              Clear(void);
   void              DrawStructure(const string symbol, const ENUM_TIMEFRAMES tf, const SMC_Swing &swings[],
                                   const SMC_StructureEvent &ev);
   void              DrawZones(const string symbol, const ENUM_TIMEFRAMES tf,
                               const SMC_OrderBlock &obs[], const SMC_Fvg &fvgs[]);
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
void CSmcChartDraw::DrawStructure(const string symbol, const ENUM_TIMEFRAMES tf,
                                  const SMC_Swing &swings[],
                                  const SMC_StructureEvent &ev)
  {
   if(!InpDrawStructure)
      return;
   if(symbol != _Symbol || tf != (ENUM_TIMEFRAMES)Period())
      return;   // only draw on the chart's own symbol/timeframe

   DeleteByPrefix(SMC_OBJ_PREFIX + "SW_");

   int count = ArraySize(swings);
   for(int i = 0; i < count; i++)
     {
      bool  isHigh = (swings[i].type == SWING_HIGH);
      string name  = StringFormat("%sSW_%d", SMC_OBJ_PREFIX, i);

      if(!ObjectCreate(0, name, OBJ_TEXT, 0, swings[i].time, swings[i].price))
         continue;

      ObjectSetString(0, name, OBJPROP_TEXT, (isHigh ? "HH" : "LL"));
      ObjectSetInteger(0, name, OBJPROP_COLOR, (isHigh ? clrTomato : clrDodgerBlue));
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, (isHigh ? ANCHOR_LOWER : ANCHOR_UPPER));
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }

   if(ev.valid)
     {
      string name = SMC_OBJ_PREFIX + "BOSLINE";
      ObjectDelete(0, name);
      datetime t1 = ev.time - PeriodSeconds(tf) * 20;
      if(ObjectCreate(0, name, OBJ_TREND, 0, t1, ev.level, ev.time, ev.level))
        {
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrGold);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, name, OBJPROP_TOOLTIP,
                         (ev.event == SMC_EVENT_CHOCH ? "CHoCH" : "BOS"));
        }
     }

   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
void CSmcChartDraw::DrawZones(const string symbol, const ENUM_TIMEFRAMES tf,
                              const SMC_OrderBlock &obs[], const SMC_Fvg &fvgs[])
  {
   if(!InpDrawZones)
      return;

   string basePrefix = SMC_OBJ_PREFIX + "ZONE_" + symbol + "_" + EnumToString(tf) + "_";
   DeleteByPrefix(basePrefix);

   datetime rightEdge = TimeCurrent() + PeriodSeconds(tf) * 10;

   int obCount = ArraySize(obs);
   for(int i = 0; i < obCount; i++)
     {
      string name = StringFormat("%sOB_%d", basePrefix, i);
      datetime left  = obs[i].time;
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, left, obs[i].high, rightEdge, obs[i].low))
         continue;

      color clr = (obs[i].bullish ? clrDodgerBlue : clrTomato);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, (obs[i].bullish ? "Bullish OB" : "Bearish OB"));
     }

   int fvgCount = ArraySize(fvgs);
   for(int i = 0; i < fvgCount; i++)
     {
      string name = StringFormat("%sFVG_%d", basePrefix, i);
      datetime left = fvgs[i].time;
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, left, fvgs[i].upper, rightEdge, fvgs[i].lower))
         continue;

      ObjectSetInteger(0, name, OBJPROP_COLOR, (fvgs[i].bullish ? clrTeal : clrChocolate));
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_FILL, false);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, (fvgs[i].bullish ? "Bullish FVG" : "Bearish FVG"));
     }

   ChartRedraw(0);
  }

#endif // __SMC_CHARTDRAW_MQH__
//+------------------------------------------------------------------+

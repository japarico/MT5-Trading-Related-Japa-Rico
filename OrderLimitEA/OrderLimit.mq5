//+------------------------------------------------------------------+
//|                              Order Manager EA with Stop Loss.mq5 |
//|                                         Copyright 2026, japarico |
//+------------------------------------------------------------------+
#property strict

#include <Trade\Trade.mqh>

#define VWMA25_PERIOD 25       // Period of the 25VWMA risk-exit indicator

input double lotSize=0.01;       // Lot Size
input int ftp=1000;              // Fake Take Profit
input int fsl=1000;              // Fake Stop Loss
input int ttp=150;               // True Take Profit
input int tsl=100;               // True Stop Loss
input int lip=100;               // Lock In Points
input int alip=120;              // Activate Lock In Points after X Points in Profit
input bool buttons=true;         // Use Buttons
input int xoff=150;              // Buttons X Offset
input int yoff=100;              // Buttons Y Offset
input int gmt=3;                 // GMT Offset
input bool DrawLines=false;      // Draw Alert Lines
input string prefix="";           // Symbol Prefix
input string suffix="";          // Symbol Suffix

input bool Alerts=true;
input double InpMaxLossPercent=5.0; // Default Max Account Loss (%)

//--- Risk management mode: which protection is armed
enum ENUM_RISK_MODE
  {
   RISK_MODE_PERCENT=0,     // Percentage (max account loss)
   RISK_MODE_UNIDADES=1,    // Unidades from 1st Position
   RISK_MODE_VWMA25=2       // 25VWMA basket return
  };

input ENUM_RISK_MODE InpRiskMode=RISK_MODE_UNIDADES; // Risk Mode active at startup
input double InpUnidades=2.5;         // Unidades (distance from 1st position)
input double InpUnidadeValue=5.0;     // USD per 1 Unidade
input bool UnidCloseAllSymbols=false; // Unidades trigger closes ALL account positions (false = this symbol only)

datetime curtime, prevtime;
int dig=1;
CTrade trade;

//--- live risk mode (selected with the buttons on the panel)
ENUM_RISK_MODE currentRiskMode=RISK_MODE_UNIDADES;

//--- 25VWMA mode: remembers that an open basket reached the losing side of the VWMA
bool vwma25BuyArmed=false;       // BUY basket has traded below 25VWMA
bool vwma25SellArmed=false;      // SELL basket has traded above 25VWMA

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   //--- start in the mode chosen in the inputs
   currentRiskMode = InpRiskMode;
   ResetVWMA25State();

   if(buttons)
     {
      //Lot Size Selector
      ObjectCreate(0,"LotMinus",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"LotMinus",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"LotMinus",OBJPROP_BGCOLOR,clrGray);
      ObjectSetInteger(0,"LotMinus",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"LotMinus",OBJPROP_XDISTANCE,xoff-15);
      ObjectSetInteger(0,"LotMinus",OBJPROP_YDISTANCE,yoff+45);
      ObjectSetInteger(0,"LotMinus",OBJPROP_XSIZE,25);
      ObjectSetInteger(0,"LotMinus",OBJPROP_YSIZE,20);
      ObjectSetInteger(0,"LotMinus",OBJPROP_STATE,0);
      ObjectSetString(0,"LotMinus",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"LotMinus",OBJPROP_TEXT,"-");
      ObjectSetInteger(0,"LotMinus",OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,"LotMinus",OBJPROP_SELECTABLE,0);

      ObjectCreate(0,"LotSize",OBJ_EDIT,0,0,0);
      ObjectSetInteger(0,"LotSize",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"LotSize",OBJPROP_BGCOLOR,clrWhite);
      ObjectSetInteger(0,"LotSize",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"LotSize",OBJPROP_XDISTANCE,xoff-40);
      ObjectSetInteger(0,"LotSize",OBJPROP_YDISTANCE,yoff+45);
      ObjectSetInteger(0,"LotSize",OBJPROP_XSIZE,50);
      ObjectSetInteger(0,"LotSize",OBJPROP_YSIZE,20);
      ObjectSetString(0,"LotSize",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"LotSize",OBJPROP_TEXT,DoubleToString(lotSize,2));
      ObjectSetInteger(0,"LotSize",OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,"LotSize",OBJPROP_READONLY,false);

      ObjectCreate(0,"LotPlus",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"LotPlus",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"LotPlus",OBJPROP_BGCOLOR,clrGray);
      ObjectSetInteger(0,"LotPlus",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"LotPlus",OBJPROP_XDISTANCE,xoff-80);
      ObjectSetInteger(0,"LotPlus",OBJPROP_YDISTANCE,yoff+45);
      ObjectSetInteger(0,"LotPlus",OBJPROP_XSIZE,25);
      ObjectSetInteger(0,"LotPlus",OBJPROP_YSIZE,20);
      ObjectSetInteger(0,"LotPlus",OBJPROP_STATE,0);
      ObjectSetString(0,"LotPlus",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"LotPlus",OBJPROP_TEXT,"+");
      ObjectSetInteger(0,"LotPlus",OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,"LotPlus",OBJPROP_SELECTABLE,0);

      //--- NEW PANEL CONTROLS: Max Loss % Selector ---
      ObjectCreate(0,"MaxLossLabel",OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,"MaxLossLabel",OBJPROP_COLOR,clrWhite);
      ObjectSetInteger(0,"MaxLossLabel",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"MaxLossLabel",OBJPROP_XDISTANCE,xoff+40);
      ObjectSetInteger(0,"MaxLossLabel",OBJPROP_YDISTANCE,yoff+70);
      ObjectSetString(0,"MaxLossLabel",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"MaxLossLabel",OBJPROP_TEXT,"Max Loss %:");
      ObjectSetInteger(0,"MaxLossLabel",OBJPROP_FONTSIZE,9);

      ObjectCreate(0,"MaxLossSize",OBJ_EDIT,0,0,0);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_BGCOLOR,clrWhite);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_XDISTANCE,xoff-40);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_YDISTANCE,yoff+68);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_XSIZE,50);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_YSIZE,20);
      ObjectSetString(0,"MaxLossSize",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"MaxLossSize",OBJPROP_TEXT,DoubleToString(InpMaxLossPercent,1));
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,"MaxLossSize",OBJPROP_READONLY,false);
      //-----------------------------------------------

      //--- PANEL CONTROLS: Risk Mode Selector (label + 3 buttons) ---
      ObjectDelete(0,"RiskModeBtn"); // remove the old single-toggle button if present

      int modeBtnW=80, modeBtnH=20, modeBtnGap=4;
      int modeRowY=yoff+111;
      // XDISTANCE is measured from the right edge to the button's anchor;
      // each button is 80 px wide and extends toward the right edge of the chart.
      int modeX25VWMA=xoff-45;                            // occupies [xoff-125 .. xoff-45] px from right
      int modeXPercent=modeX25VWMA+modeBtnW+modeBtnGap;   // occupies [xoff-41  .. xoff+39] px from right
      int modeXUnidades=modeXPercent+modeBtnW+modeBtnGap; // occupies [xoff+43  .. xoff+123] px from right

      ObjectDelete(0,"RiskModeLabel");
      ObjectCreate(0,"RiskModeLabel",OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,"RiskModeLabel",OBJPROP_COLOR,clrWhite);
      ObjectSetInteger(0,"RiskModeLabel",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"RiskModeLabel",OBJPROP_XDISTANCE,modeXUnidades);
      ObjectSetInteger(0,"RiskModeLabel",OBJPROP_YDISTANCE,modeRowY+modeBtnH+4); // label sits above the buttons
      ObjectSetString(0,"RiskModeLabel",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"RiskModeLabel",OBJPROP_TEXT,"Active Mode: Unidades");
      ObjectSetInteger(0,"RiskModeLabel",OBJPROP_FONTSIZE,9);

      CreateRiskModeButton("RiskModeBtnUnidades","Unidades",modeXUnidades,modeRowY,modeBtnW,modeBtnH);
      CreateRiskModeButton("RiskModeBtnPercentage","Percentage",modeXPercent,modeRowY,modeBtnW,modeBtnH);
      CreateRiskModeButton("RiskModeBtn25VWMA","25VWMA",modeX25VWMA,modeRowY,modeBtnW,modeBtnH);
      //---------------------------------------------------------------

      //--- apply the active mode to the panel (label + button highlight)
      ApplyRiskModeUI();

      //Buys
      ObjectCreate(0,"BuyMarket",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_BGCOLOR,clrLime);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_XDISTANCE,xoff);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_YDISTANCE,yoff);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_XSIZE,50);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_YSIZE,15);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_STATE,0);
      ObjectSetString(0,"BuyMarket",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"BuyMarket",OBJPROP_TEXT,"Buy");
      ObjectSetInteger(0,"BuyMarket",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,"BuyMarket",OBJPROP_SELECTABLE,0);

      //Sells
      ObjectCreate(0,"SellMarket",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"SellMarket",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"SellMarket",OBJPROP_BGCOLOR,clrRed);
      ObjectSetInteger(0,"SellMarket",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"SellMarket",OBJPROP_XDISTANCE,xoff);
      ObjectSetInteger(0,"SellMarket",OBJPROP_YDISTANCE,yoff-20);
      ObjectSetInteger(0,"SellMarket",OBJPROP_XSIZE,50);
      ObjectSetInteger(0,"SellMarket",OBJPROP_YSIZE,15);
      ObjectSetInteger(0,"SellMarket",OBJPROP_STATE,0);
      ObjectSetString(0,"SellMarket",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"SellMarket",OBJPROP_TEXT,"Sell");
      ObjectSetInteger(0,"SellMarket",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,"SellMarket",OBJPROP_SELECTABLE,0);

      ObjectCreate(0,"CloseP",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"CloseP",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"CloseP",OBJPROP_BGCOLOR,clrOrange);
      ObjectSetInteger(0,"CloseP",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"CloseP",OBJPROP_XDISTANCE,xoff);
      ObjectSetInteger(0,"CloseP",OBJPROP_YDISTANCE,yoff+20);
      ObjectSetInteger(0,"CloseP",OBJPROP_XSIZE,125);
      ObjectSetInteger(0,"CloseP",OBJPROP_YSIZE,15);
      ObjectSetInteger(0,"CloseP",OBJPROP_STATE,0);
      ObjectSetString(0,"CloseP",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"CloseP",OBJPROP_TEXT,"Close Profit");
      ObjectSetInteger(0,"CloseP",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,"CloseP",OBJPROP_SELECTABLE,0);

      ObjectCreate(0,"SetBE",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"SetBE",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"SetBE",OBJPROP_BGCOLOR,clrDodgerBlue);
      ObjectSetInteger(0,"SetBE",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"SetBE",OBJPROP_XDISTANCE,xoff);
      ObjectSetInteger(0,"SetBE",OBJPROP_YDISTANCE,yoff-60);
      ObjectSetInteger(0,"SetBE",OBJPROP_XSIZE,125);
      ObjectSetInteger(0,"SetBE",OBJPROP_YSIZE,15);
      ObjectSetInteger(0,"SetBE",OBJPROP_STATE,0);
      ObjectSetString(0,"SetBE",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"SetBE",OBJPROP_TEXT,"Set to Break Even");
      ObjectSetInteger(0,"SetBE",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,"SetBE",OBJPROP_SELECTABLE,0);

      ObjectCreate(0,"CloseA",OBJ_BUTTON,0,0,0);
      ObjectSetInteger(0,"CloseA",OBJPROP_COLOR,clrBlack);
      ObjectSetInteger(0,"CloseA",OBJPROP_BGCOLOR,clrOrange);
      ObjectSetInteger(0,"CloseA",OBJPROP_CORNER,CORNER_RIGHT_LOWER);
      ObjectSetInteger(0,"CloseA",OBJPROP_XDISTANCE,xoff);
      ObjectSetInteger(0,"CloseA",OBJPROP_YDISTANCE,yoff-40);
      ObjectSetInteger(0,"CloseA",OBJPROP_XSIZE,125);
      ObjectSetInteger(0,"CloseA",OBJPROP_YSIZE,15);
      ObjectSetInteger(0,"CloseA",OBJPROP_STATE,0);
      ObjectSetString(0,"CloseA",OBJPROP_FONT,"Arial");
      ObjectSetString(0,"CloseA",OBJPROP_TEXT,"Close All");
      ObjectSetInteger(0,"CloseA",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,"CloseA",OBJPROP_SELECTABLE,0);
     }
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectDelete(0,"LotMinus");
   ObjectDelete(0,"LotSize");
   ObjectDelete(0,"LotPlus");
   ObjectDelete(0,"MaxLossLabel");
   ObjectDelete(0,"MaxLossSize");
   ObjectDelete(0,"RiskModeBtn");
   ObjectDelete(0,"RiskModeLabel");
   ObjectDelete(0,"RiskModeBtnUnidades");
   ObjectDelete(0,"RiskModeBtnPercentage");
   ObjectDelete(0,"RiskModeBtn25VWMA");
   ObjectDelete(0,"BuyMarket");
   ObjectDelete(0,"SellMarket");
   ObjectDelete(0,"CloseP");
   ObjectDelete(0,"CloseA");
   ObjectDelete(0,"SetBE");
  }

//+------------------------------------------------------------------+
//| ChartEvent function                                              |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      // --- RISK MODE BUTTONS ---
      if(sparam == "RiskModeBtnUnidades" || sparam == "RiskModeBtnPercentage" || sparam == "RiskModeBtn25VWMA")
        {
         if(sparam == "RiskModeBtnUnidades")
            SetRiskMode(RISK_MODE_UNIDADES);
         else if(sparam == "RiskModeBtnPercentage")
            SetRiskMode(RISK_MODE_PERCENT);
         else
            SetRiskMode(RISK_MODE_VWMA25);

         ObjectSetInteger(0,sparam,OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- BUY BUTTON ---
      if(sparam == "BuyMarket")
        {
         double currentLotSize = StringToDouble(ObjectGetString(0,"LotSize",OBJPROP_TEXT));
         double ask_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(trade.Buy(currentLotSize, _Symbol, ask_price, 0, 0, "Order Manager"))
           {
            // Success
           }
         else
            Print("OrderSend Buy Error: ", GetLastError());

         ObjectSetInteger(0,"BuyMarket",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- SELL BUTTON ---
      if(sparam == "SellMarket")
        {
         double currentLotSize = StringToDouble(ObjectGetString(0,"LotSize",OBJPROP_TEXT));
         double bid_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         if(trade.Sell(currentLotSize, _Symbol, bid_price, 0, 0, "Order Manager"))
           {
            // Success
           }
         else
            Print("OrderSend Sell Error: ", GetLastError());

         ObjectSetInteger(0,"SellMarket",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- LOT MINUS ---
      if(sparam == "LotMinus")
        {
         double currentLot = StringToDouble(ObjectGetString(0,"LotSize",OBJPROP_TEXT));
         currentLot = MathMax(0.01, currentLot - 0.01);
         ObjectSetString(0,"LotSize",OBJPROP_TEXT,DoubleToString(currentLot,2));
         ObjectSetInteger(0,"LotMinus",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- LOT PLUS ---
      if(sparam == "LotPlus")
        {
         double currentLot = StringToDouble(ObjectGetString(0,"LotSize",OBJPROP_TEXT));
         currentLot = currentLot + 0.01;
         ObjectSetString(0,"LotSize",OBJPROP_TEXT,DoubleToString(currentLot,2));
         ObjectSetInteger(0,"LotPlus",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- CLOSE PROFIT ---
      if(sparam == "CloseP")
        {
         for(int i=PositionsTotal()-1;i>=0;i--)
           {
            ulong ticket = PositionGetTicket(i);
            if(ticket <= 0) continue;
            if(!PositionSelectByTicket(ticket)) continue;
            if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

            double profit = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            if(profit >= 0)
              {
               if(!trade.PositionClose(ticket))
                  Print("PositionClose Error: ", GetLastError());
              }
           }
         ObjectSetInteger(0,"CloseP",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- SET BREAK EVEN ---
      if(sparam == "SetBE")
        {
         datetime last_open_time = 0;
         double last_open_price = 0;
         ulong last_order_ticket = 0;

         for(int i=PositionsTotal()-1; i>=0; i--)
           {
            ulong ticket = PositionGetTicket(i);
            if(ticket <= 0) continue;
            if(PositionSelectByTicket(ticket) && PositionGetString(POSITION_SYMBOL) == _Symbol)
              {
               if((datetime)PositionGetInteger(POSITION_TIME) > last_open_time)
                 {
                  last_open_time = (datetime)PositionGetInteger(POSITION_TIME);
                  last_open_price = PositionGetDouble(POSITION_PRICE_OPEN);
                  last_order_ticket = ticket;
                 }
              }
           }

         if(last_order_ticket > 0)
           {
            for(int j=PositionsTotal()-1; j>=0; j--)
              {
               ulong ticket = PositionGetTicket(j);
               if(ticket <= 0) continue;
               if(PositionSelectByTicket(ticket) && PositionGetString(POSITION_SYMBOL) == _Symbol)
                 {
                  long type = PositionGetInteger(POSITION_TYPE);
                  double tp = PositionGetDouble(POSITION_TP);
                  double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
                  double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

                  if(type == POSITION_TYPE_BUY && last_open_price < ask)
                    {
                     if(!trade.PositionModify(ticket, last_open_price, tp))
                        Print("PositionModify Error: ", GetLastError());
                    }
                  else if(type == POSITION_TYPE_SELL && last_open_price > bid)
                    {
                     if(!trade.PositionModify(ticket, last_open_price, tp))
                        Print("PositionModify Error: ", GetLastError());
                    }
                 }
              }
           }
         ObjectSetInteger(0,"SetBE",OBJPROP_STATE,0);
         ChartRedraw();
        }

      // --- CLOSE ALL ---
      if(sparam == "CloseA")
        {
         ForceCloseAll();
         ResetVWMA25State();
         ObjectSetInteger(0,"CloseA",OBJPROP_STATE,0);
         ChartRedraw();
        }
     }
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   //--- risk management: run the protection of the selected mode only
   if(currentRiskMode == RISK_MODE_PERCENT)
      CheckAndCloseOnMaxLoss();
   else if(currentRiskMode == RISK_MODE_UNIDADES)
      CheckAndCloseOnUnidades();
   else
      CheckAndCloseOnVWMA25();

   if(_Digits==3 || _Digits==5) dig=10;
   else dig=1;

   CheckLines();
   DeleteOldLines();

   if(PositionsTotal()>0)
     {
      for(int o=PositionsTotal()-1;o>=0;o--)
        {
         ulong ticket = PositionGetTicket(o);
         if(ticket <= 0) continue;
         if(PositionSelectByTicket(ticket))
           {
            if(PositionGetString(POSITION_SYMBOL) == _Symbol)
              {
               double thesl = ObjectGetDouble(0, IntegerToString(ticket) + " SL", OBJPROP_PRICE, 0);
               double thetp = ObjectGetDouble(0, IntegerToString(ticket) + " TP", OBJPROP_PRICE, 0);
              }
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Creates one of the risk mode selector buttons                    |
//+------------------------------------------------------------------+
void CreateRiskModeButton(const string name,const string text,const int x,const int y,const int width,const int height)
{
   ObjectDelete(0,name);
   ObjectCreate(0,name,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clrBlack);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,clrGray);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_RIGHT_LOWER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,width);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,height);
   ObjectSetInteger(0,name,OBJPROP_STATE,0);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,0);
}

//+------------------------------------------------------------------+
//| Highlights the selected risk-mode button                         |
//+------------------------------------------------------------------+
void UpdateRiskModeButton(const string name,const bool active)
{
   ObjectSetInteger(0,name,OBJPROP_STATE,0);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,active ? clrGold : clrGray);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clrBlack);
}

//+------------------------------------------------------------------+
//| Applies the active risk mode to the panel                        |
//| (updates the active-mode label and button highlighting)          |
//+------------------------------------------------------------------+
void ApplyRiskModeUI()
{
   if(!buttons) return;

   string modeName="Unidades";
   if(currentRiskMode == RISK_MODE_PERCENT)
      modeName="Percentage";
   else if(currentRiskMode == RISK_MODE_VWMA25)
      modeName="25VWMA";

   ObjectSetString(0,"RiskModeLabel",OBJPROP_TEXT,"Active Mode: "+modeName);

   UpdateRiskModeButton("RiskModeBtnUnidades",currentRiskMode == RISK_MODE_UNIDADES);
   UpdateRiskModeButton("RiskModeBtnPercentage",currentRiskMode == RISK_MODE_PERCENT);
   UpdateRiskModeButton("RiskModeBtn25VWMA",currentRiskMode == RISK_MODE_VWMA25);

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Switches the live risk mode                                      |
//+------------------------------------------------------------------+
void SetRiskMode(const ENUM_RISK_MODE mode)
{
   if(currentRiskMode != mode)
      ResetVWMA25State();

   currentRiskMode = mode;
   ApplyRiskModeUI();
}

//+------------------------------------------------------------------+
//| Automatic Account Drawdown Protection Logic                      |
//+------------------------------------------------------------------+
void CheckAndCloseOnMaxLoss()
{
   double acc_balance = AccountInfoDouble(ACCOUNT_BALANCE);
   if(acc_balance <= 0) return;

   double maxLossLimit = StringToDouble(ObjectGetString(0, "MaxLossSize", OBJPROP_TEXT));
   if(maxLossLimit <= 0) maxLossLimit = InpMaxLossPercent;

   double acc_equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double currentLossPercent = ((acc_balance - acc_equity) / acc_balance) * 100.0;

   if(currentLossPercent >= maxLossLimit)
   {
      Alert("CRITICAL: Max account loss limit breached! Liquidation triggered.");
      ForceCloseAll();
   }
}

//+------------------------------------------------------------------+
//| Unidades Protection Logic                                        |
//|                                                                  |
//| Tracks the 1st (oldest) BUY and the 1st (oldest) SELL position   |
//| opened on this symbol. 1 unidade = InpUnidadeValue (5 USD) of    |
//| price movement. If price moves "Unidades" (default 2.5) unidades |
//| AGAINST the 1st position, all positions are closed:              |
//|   BUY basket : Bid <= 1st Buy open price  - (unidades x USD)     |
//|   SELL basket: Ask >= 1st Sell open price + (unidades x USD)     |
//| Scanned fresh on every tick, so it also works after a terminal   |
//| restart and adapts if the 1st position is closed manually.       |
//+------------------------------------------------------------------+
void CheckAndCloseOnUnidades()
{
   //--- settings come from the EA input parameters (not editable on the chart panel)
   double unidCount = InpUnidades;
   double unidValue = InpUnidadeValue;

   //--- distance in price terms (quote currency, e.g. USD on XAUUSD)
   double threshold = unidCount * unidValue;
   if(threshold <= 0) return;

   //--- find the 1st (oldest) BUY and the 1st (oldest) SELL on this symbol
   int      buyCount=0, sellCount=0;
   datetime firstBuyTime=0, firstSellTime=0;
   ulong    firstBuyTicket=0, firstSellTicket=0;
   double   firstBuyPrice=0.0, firstSellPrice=0.0;

   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
      long type = PositionGetInteger(POSITION_TYPE);

      if(type == POSITION_TYPE_BUY)
        {
         buyCount++;
         if(firstBuyTicket == 0 || openTime < firstBuyTime ||
            (openTime == firstBuyTime && ticket < firstBuyTicket))
           {
            firstBuyTicket = ticket;
            firstBuyTime   = openTime;
            firstBuyPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
           }
        }
      else if(type == POSITION_TYPE_SELL)
        {
         sellCount++;
         if(firstSellTicket == 0 || openTime < firstSellTime ||
            (openTime == firstSellTime && ticket < firstSellTicket))
           {
            firstSellTicket = ticket;
            firstSellTime   = openTime;
            firstSellPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
           }
        }
     }

   //--- check the trigger against each basket
   bool   trigger=false;
   string reason="";

   if(buyCount > 0 && firstBuyPrice > 0)
     {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double triggerPrice = firstBuyPrice - threshold;
      if(bid <= triggerPrice)
        {
         trigger = true;
         reason = StringFormat("BUY basket: Bid %s <= %s (1st Buy @ %s - %.2f unidades x %.2f)",
                               DoubleToString(bid, _Digits),
                               DoubleToString(triggerPrice, _Digits),
                               DoubleToString(firstBuyPrice, _Digits),
                               unidCount, unidValue);
        }
     }

   if(!trigger && sellCount > 0 && firstSellPrice > 0)
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double triggerPrice = firstSellPrice + threshold;
      if(ask >= triggerPrice)
        {
         trigger = true;
         reason = StringFormat("SELL basket: Ask %s >= %s (1st Sell @ %s + %.2f unidades x %.2f)",
                               DoubleToString(ask, _Digits),
                               DoubleToString(triggerPrice, _Digits),
                               DoubleToString(firstSellPrice, _Digits),
                               unidCount, unidValue);
        }
     }

   if(trigger)
     {
      Alert("UNIDADES LIMIT HIT on ", _Symbol, "! Closing all positions. ", reason);
      Print("UNIDADES LIMIT HIT on ", _Symbol, "! ", reason);

      if(UnidCloseAllSymbols)
         ForceCloseAll();        // every position and pending order on the account
      else
         ForceCloseAllSymbol();  // only positions/pending orders of this chart's symbol
     }
}

//+------------------------------------------------------------------+
//| 25VWMA Protection Logic                                          |
//|                                                                  |
//| VWMA(25) = SUM(Close * TickVolume, 25) / SUM(TickVolume, 25)      |
//| on the current chart symbol and timeframe. The current forming   |
//| bar is included so the value follows the VWMA line on the chart. |
//|                                                                  |
//| BUY basket : arm once Bid trades below VWMA; close every BUY     |
//|              position of this symbol when Bid touches/crosses    |
//|              back up to the VWMA (Bid >= VWMA).                  |
//| SELL basket: arm once Bid trades above VWMA; close every SELL    |
//|              position of this symbol when Bid touches/crosses    |
//|              back down to the VWMA (Bid <= VWMA).                |
//| Added positions belong to the same basket and are closed too.    |
//+------------------------------------------------------------------+
void ResetVWMA25State()
{
   vwma25BuyArmed=false;
   vwma25SellArmed=false;
}

//+------------------------------------------------------------------+
//| Computes the 25-period Volume Weighted Moving Average            |
//+------------------------------------------------------------------+
double CalculateVWMA25()
{
   MqlRates rates[];
   ArraySetAsSeries(rates,true);
   int copied=CopyRates(_Symbol,_Period,0,VWMA25_PERIOD,rates);
   if(copied < VWMA25_PERIOD)
      return 0.0;

   double weightedSum=0.0;
   double volumeSum=0.0;
   for(int i=0;i<VWMA25_PERIOD;i++)
   {
      double volume=(double)rates[i].tick_volume;
      weightedSum+=rates[i].close*volume;
      volumeSum+=volume;
   }
   if(volumeSum<=0.0)
      return 0.0;

   return weightedSum/volumeSum;
}

//+------------------------------------------------------------------+
//| Closes every open position of one direction on this symbol       |
//+------------------------------------------------------------------+
int CloseVWMA25Basket(const long positionType)
{
   int closed=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_TYPE)!=positionType) continue;

      if(trade.PositionClose(ticket))
         closed++;
      else
         Print("25VWMA PositionClose Error: ticket=",ticket,", error=",GetLastError());
   }
   ChartRedraw();
   return closed;
}

//+------------------------------------------------------------------+
//| Checks whether an open basket has returned to the 25VWMA         |
//+------------------------------------------------------------------+
void CheckAndCloseOnVWMA25()
{
   double vwma=CalculateVWMA25();
   if(vwma<=0.0) return;

   //--- count open positions of this symbol by direction
   int buyCount=0, sellCount=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;

      long type=PositionGetInteger(POSITION_TYPE);
      if(type==POSITION_TYPE_BUY)
         buyCount++;
      else if(type==POSITION_TYPE_SELL)
         sellCount++;
   }

   //--- a closed basket cannot trigger or stay armed
   if(buyCount==0) vwma25BuyArmed=false;
   if(sellCount==0) vwma25SellArmed=false;
   if(buyCount==0 && sellCount==0) return;

   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   if(bid<=0.0) return;

   //--- update arming state and decide triggers from this tick's Bid
   bool buyTrigger=false, sellTrigger=false;
   if(buyCount>0)
   {
      if(vwma25BuyArmed && bid>=vwma)
         buyTrigger=true;
      else if(bid<vwma)
         vwma25BuyArmed=true;
   }
   if(sellCount>0)
   {
      if(vwma25SellArmed && bid<=vwma)
         sellTrigger=true;
      else if(bid>vwma)
         vwma25SellArmed=true;
   }

   if(buyTrigger)
   {
      vwma25BuyArmed=false;
      Print("25VWMA EXIT on ",_Symbol,": BUY basket returned to VWMA from below (Bid ",
            DoubleToString(bid,_Digits)," >= VWMA ",DoubleToString(vwma,_Digits),
            "). Closing all BUY positions on ",_Symbol,".");
      if(Alerts)
         Alert("25VWMA EXIT on ",_Symbol,"! BUY basket touched 25VWMA from below. Closing all BUY positions.");

      int closed=CloseVWMA25Basket(POSITION_TYPE_BUY);
      Print("25VWMA EXIT on ",_Symbol,": closed ",closed," BUY position(s).");
   }

   if(sellTrigger)
   {
      vwma25SellArmed=false;
      Print("25VWMA EXIT on ",_Symbol,": SELL basket returned to VWMA from above (Bid ",
            DoubleToString(bid,_Digits)," <= VWMA ",DoubleToString(vwma,_Digits),
            "). Closing all SELL positions on ",_Symbol,".");
      if(Alerts)
         Alert("25VWMA EXIT on ",_Symbol,"! SELL basket touched 25VWMA from above. Closing all SELL positions.");

      int closed=CloseVWMA25Basket(POSITION_TYPE_SELL);
      Print("25VWMA EXIT on ",_Symbol,": closed ",closed," SELL position(s).");
   }
}

//+------------------------------------------------------------------+
//| Loop through all open positions on the account and close them   |
//+------------------------------------------------------------------+
void ForceCloseAll()
{
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(PositionSelectByTicket(ticket))
        {
         if(!trade.PositionClose(ticket))
           {
            Print("ForceCloseAll PositionClose Error: ", GetLastError());
           }
        }
     }

   for(int i=OrdersTotal()-1; i>=0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket <= 0) continue;
      if(OrderSelect(ticket))
        {
         if(!trade.OrderDelete(ticket))
           {
            Print("ForceCloseAll OrderDelete Error: ", GetLastError());
           }
        }
     }
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Close all positions and delete pending orders of THIS symbol only|
//+------------------------------------------------------------------+
void ForceCloseAllSymbol()
{
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket <= 0) continue;
      if(PositionSelectByTicket(ticket))
        {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol)
           {
            if(!trade.PositionClose(ticket))
              {
               Print("ForceCloseAllSymbol PositionClose Error: ", GetLastError());
              }
           }
        }
     }

   for(int i=OrdersTotal()-1; i>=0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket <= 0) continue;
      if(OrderSelect(ticket))
        {
         if(OrderGetString(ORDER_SYMBOL) == _Symbol)
           {
            if(!trade.OrderDelete(ticket))
              {
               Print("ForceCloseAllSymbol OrderDelete Error: ", GetLastError());
              }
           }
        }
     }
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Placeholder structural stubs for incomplete custom logic functions|
//+------------------------------------------------------------------+
void CheckLines()
{
   // Add custom manual line checking logic here if applicable
}

void DeleteOldLines()
{
   // Add clean up logic for expired lines here if applicable
}
//+------------------------------------------------------------------+

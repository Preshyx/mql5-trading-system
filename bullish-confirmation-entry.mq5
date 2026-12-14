//+------------------------------------------------------------------+
//|                                                    STAR_DRTE.mq5 |
//| Dynamic Reverse Trail Engine - Candle Pattern Edition v5.0       |
//| Bearish → 3 Bullish closes → Buy with 1:1 RR                     |
//| Timeframes: M1 and M5 only                                       |
//+------------------------------------------------------------------+
#property copyright "Golden Edge"
#property version   "5.00"
#property strict
// Public portfolio edition: account-specific licence checks and identifiers removed.
#property description "STAR_DRTE v5: After 1 Bearish + 3 Bullish closes → Buy 1:1"
input double InpLotSize        = 0.2;
input int    InpSlippage       = 30;
input int    InpMagic          = 202618;
input int    InpMaxSpread      = 50;
input bool   InpDebug          = true;

double g_point = 0;
int    g_digits = 0;
int    g_stopsLevel = 0;
datetime g_lastBarTime = 0;
int      g_bullishCount = 0;
bool     g_waitingForBullish = false;
double   g_bearishLow = 0;

int OnInit()
{
   ENUM_TIMEFRAMES tf = Period();
   if(tf != PERIOD_M1 && tf != PERIOD_M5)
   {
      Alert("STAR_DRTE: This EA only works on M1 and M5 timeframes!");
      return INIT_FAILED;
   }

   g_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(g_point <= 0) g_point = 0.001;

   g_lastBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   g_bullishCount = 0;
   g_waitingForBullish = false;
   g_bearishLow = 0;

   if(InpDebug)
      Print("STAR_DRTE v5.00 started | TF=", EnumToString(tf), " | Lot=", InpLotSize);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(InpDebug) Print("STAR_DRTE stopped");
}

void OnTick()
{
   if(CountMyPositions() > 0) return;

   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread) return;

   datetime currentBar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBar == g_lastBarTime) return;
   g_lastBarTime = currentBar;

   double open1  = iOpen(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double low1   = iLow(_Symbol, PERIOD_CURRENT, 1);

   bool isBearish = (close1 < open1);
   bool isBullish = (close1 > open1);

   if(!g_waitingForBullish)
   {
      if(isBearish)
      {
         g_waitingForBullish = true;
         g_bullishCount = 0;
         g_bearishLow = low1;
         if(InpDebug)
            Print("STAR_DRTE: Bearish candle detected @ ", DoubleToString(close1, g_digits),
                  " | Now waiting for 3 consecutive bullish closes");
      }
   }
   else
   {
      if(isBullish)
      {
         g_bullishCount++;
         if(InpDebug)
            Print("STAR_DRTE: Bullish candle #", g_bullishCount, " closed");

         if(g_bullishCount >= 3)
         {
            if(InpDebug)
               Print("STAR_DRTE: 3 Bullish closes confirmed → OPENING BUY");
            OpenBuy(g_bearishLow);
            g_waitingForBullish = false;
            g_bullishCount = 0;
            g_bearishLow = 0;
         }
      }
      else
      {
         if(InpDebug)
            Print("STAR_DRTE: Sequence broken (non-bullish candle). Resetting.");
         g_waitingForBullish = false;
         g_bullishCount = 0;
         g_bearishLow = 0;

         if(isBearish)
         {
            g_waitingForBullish = true;
            g_bullishCount = 0;
            g_bearishLow = low1;
            if(InpDebug)
               Print("STAR_DRTE: New bearish candle detected – restarting count");
         }
      }
   }
}

void OpenBuy(double bearishLow)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl = NormalizeDouble(bearishLow, g_digits);
   double minDist = g_stopsLevel * g_point;
   if((ask - sl) < minDist)
      sl = NormalizeDouble(ask - minDist, g_digits);

   double risk = ask - sl;
   if(risk <= 0) return;

   double tp = NormalizeDouble(ask + risk, g_digits);

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = InpLotSize;
   req.type         = ORDER_TYPE_BUY;
   req.price        = ask;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ORDER_FILLING_IOC;
   req.comment      = "DRTE_Buy";

   if(OrderSend(req, res))
   {
      if(InpDebug)
         Print("STAR_DRTE: BUY opened | Entry=", DoubleToString(ask, g_digits),
               " | SL=", DoubleToString(sl, g_digits),
               " | TP=", DoubleToString(tp, g_digits), " | RR=1:1");
   }
   else if(InpDebug)
      Print("STAR_DRTE: Buy failed | Error=", GetLastError());
}

int CountMyPositions()
{
   int count = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      count++;
   }
   return count;
}
//+------------------------------------------------------------------+
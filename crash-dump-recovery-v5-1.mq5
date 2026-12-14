//+------------------------------------------------------------------+
//|                                                    STAR_DRTE.mq5 |
//| Crash Dump Recovery Strategy v5.1                                |
//| After bearish dump → wait 3 bullish closes → Buy 1:1             |
//+------------------------------------------------------------------+
#property copyright "Golden Edge"
#property version   "5.10"
#property strict
// Public portfolio edition: account-specific licence checks and identifiers removed.
#property description "After 1 Bearish + 3 Bullish closes → Buy. SL at bearish low. TP 1:1"
input double InpLotSize     = 0.2;
input int    InpSlippage    = 50;
input int    InpMagic       = 202619;
input int    InpMaxSpread   = 80;
input bool   InpDebug       = true;

double g_point;
int    g_digits;
int    g_stopsLevel;
datetime g_lastBarTime = 0;
int      g_state = 0;
int      g_bullCount = 0;
double   g_slPrice = 0;

int OnInit()
{
   ENUM_TIMEFRAMES tf = Period();
   if(tf != PERIOD_M1 && tf != PERIOD_M5)
   {
      Alert("STAR_DRTE only works on M1 and M5");
      return INIT_FAILED;
   }

   g_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(g_point <= 0) g_point = 0.001;

   g_lastBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   g_state = 0;
   g_bullCount = 0;
   g_slPrice = 0;

   Print("STAR_DRTE v5.10 started on ", _Symbol, " ", EnumToString(tf));
   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(CountPositions() > 0) return;

   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread) return;

   datetime barTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(barTime == g_lastBarTime) return;
   g_lastBarTime = barTime;

   double open1  = iOpen(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double low1   = iLow(_Symbol, PERIOD_CURRENT, 1);

   bool bearish = (close1 < open1);
   bool bullish = (close1 > open1);

   if(InpDebug)
   {
      string type = bearish ? "BEARISH" : (bullish ? "BULLISH" : "DOJI");
      Print("New candle closed: ", type, " | O=", DoubleToString(open1,g_digits),
            " C=", DoubleToString(close1,g_digits));
   }

   if(g_state == 0)
   {
      if(bearish)
      {
         g_state = 1;
         g_bullCount = 0;
         g_slPrice = low1;
         if(InpDebug)
            Print(">>> BEARISH DUMP detected. SL will be at ", DoubleToString(g_slPrice, g_digits),
                  ". Now waiting for 3 bullish candles...");
      }
   }
   else if(g_state == 1)
   {
      if(bullish)
      {
         g_bullCount++;
         if(InpDebug)
            Print("Bullish candle #", g_bullCount, " of 3");

         if(g_bullCount >= 3)
         {
            if(InpDebug)
               Print(">>> 3 BULLISH candles confirmed. OPENING BUY now");
            OpenBuyTrade(g_slPrice);
            g_state = 0;
            g_bullCount = 0;
            g_slPrice = 0;
         }
      }
      else
      {
         if(InpDebug)
            Print("Sequence broken. Resetting...");
         g_state = 0;
         g_bullCount = 0;
         g_slPrice = 0;

         if(bearish)
         {
            g_state = 1;
            g_bullCount = 0;
            g_slPrice = low1;
            if(InpDebug)
               Print(">>> New BEARISH dump detected. Restarting count. SL=", DoubleToString(g_slPrice, g_digits));
         }
      }
   }
}

void OpenBuyTrade(double slPrice)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl = NormalizeDouble(slPrice, g_digits);

   double minDist = (g_stopsLevel + 5) * g_point;
   if(ask - sl < minDist)
      sl = NormalizeDouble(ask - minDist, g_digits);

   double risk = ask - sl;
   if(risk <= 0)
   {
      if(InpDebug) Print("Invalid risk distance. Trade skipped.");
      return;
   }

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
   req.comment      = "DRTE_DumpBuy";

   if(OrderSend(req, res))
      Print("BUY OPENED | Entry=", DoubleToString(ask, g_digits),
            " SL=", DoubleToString(sl, g_digits),
            " TP=", DoubleToString(tp, g_digits), " RR=1:1");
   else
      Print("BUY FAILED | Error=", GetLastError(), " Retcode=", res.retcode);
}

int CountPositions()
{
   int cnt = 0;
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      cnt++;
   }
   return cnt;
}
//+------------------------------------------------------------------+
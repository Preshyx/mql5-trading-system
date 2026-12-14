//+------------------------------------------------------------------+
//|                                                     STAR_T11.mq5 |
//| 4-Candle Sequence Strategy (Remake of T4)                        |
//| Gold focused | M5 | 1:1 RR | 1% Risk | Direction Filter          |
//| Pure MQL5 – No libraries                                         |
//+------------------------------------------------------------------+
#property copyright "Golden Edge"
#property version   "11.00"
#property strict
// Public portfolio edition: account-specific licence checks and identifiers removed.
#property description "STAR T11: 4 consecutive same-direction candles. 1:1 RR. Max 3000 points. 1% risk. One trade at a time. Direction filter."

input group "=== Core Settings ==="
input double InpRiskPercent       = 1.0;
input int    InpMaxSequencePoints = 3000;
input int    InpSlippage          = 30;
input int    InpMagic             = 202611;

input group "=== Direction Control ==="
input bool   InpUseDirectionFilter = false;
input bool   InpBuyOnly           = false;
input bool   InpSellOnly          = false;

input group "=== Risk & Daily Limits ==="
input double InpMaxDailyLossPct   = 5.0;
input double InpDailyProfitTarget = 100.0; // Original default retained; review before any testing.

input group "=== Session (optional) ==="
input bool   InpUseSessionFilter  = false;
input int    InpStartHour         = 7;
input int    InpEndHour           = 21;

input group "=== Filters ==="
input bool   InpUseSpreadFilter   = true;
input int    InpMaxSpread         = 50;

input group "=== Debug ==="
input bool   InpDebug             = true;

double   g_point            = 0.0;
int      g_digits           = 0;
int      g_stopsLevel       = 0;
datetime g_lastBarTime      = 0;
datetime g_lastTradeDay     = 0;
double   g_dayStartBalance  = 0.0;
bool     g_tradingEnabled   = true;
int      g_tradesToday      = 0;

int OnInit()
{
   g_point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

   if(g_digits == 3 || g_digits == 5)
      g_point *= 10.0;

   g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_lastTradeDay    = GetDayStart(TimeCurrent());
   g_lastBarTime     = iTime(_Symbol, PERIOD_CURRENT, 0);
   g_tradingEnabled  = true;
   g_tradesToday     = 0;

   if(InpDebug)
   {
      Print("STAR T11 v11.00 initialized on ", _Symbol);
      Print("Risk: ", InpRiskPercent, "% | Max Sequence: ", InpMaxSequencePoints, " points | Daily Target: ", InpDailyProfitTarget, "%");
   }
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(InpDebug) Print("STAR T11 deinitialized");
}

void OnTick()
{
   datetime today = GetDayStart(TimeCurrent());
   if(today != g_lastTradeDay)
   {
      g_lastTradeDay    = today;
      g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      g_tradesToday     = 0;
      g_tradingEnabled  = true;
      if(InpDebug) Print("STAR T11: New day – counters reset. Balance: ", DoubleToString(g_dayStartBalance, 2));
   }

   if(!g_tradingEnabled) return;

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double dailyLossPct = 0.0;
   if(g_dayStartBalance > 0)
      dailyLossPct = (g_dayStartBalance - equity) / g_dayStartBalance * 100.0;

   if(dailyLossPct >= InpMaxDailyLossPct)
   {
      g_tradingEnabled = false;
      CloseAllPositions();
      if(InpDebug) Print("STAR T11: Daily loss limit hit (", DoubleToString(dailyLossPct, 2), "%) – trading stopped for today");
      return;
   }

   double dailyProfitPct = 0.0;
   if(g_dayStartBalance > 0)
      dailyProfitPct = (equity - g_dayStartBalance) / g_dayStartBalance * 100.0;

   if(dailyProfitPct >= InpDailyProfitTarget)
   {
      g_tradingEnabled = false;
      if(InpDebug) Print("STAR T11: Daily profit target reached (", DoubleToString(dailyProfitPct, 2), "%) – trading stopped for today");
      return;
   }

   if(CountPositions() > 0) return;
   if(InpUseSessionFilter && !IsBusySession()) return;

   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(InpUseSpreadFilter && spread > InpMaxSpread) return;

   datetime currentBar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(currentBar == g_lastBarTime) return;
   g_lastBarTime = currentBar;

   int direction = CheckFourCandleSequence();
   if(direction == 0) return;

   if(InpUseDirectionFilter)
   {
      if(InpBuyOnly && direction < 0) return;
      if(InpSellOnly && direction > 0) return;
      if(!InpBuyOnly && !InpSellOnly) return;
   }

   if(direction > 0)
      OpenBuy();
   else
      OpenSell();
}

int CheckFourCandleSequence()
{
   bool allBullish = true;
   bool allBearish = true;
   double highest = -DBL_MAX;
   double lowest  = DBL_MAX;

   for(int i = 1; i <= 4; i++)
   {
      double open  = iOpen(_Symbol, PERIOD_CURRENT, i);
      double close = iClose(_Symbol, PERIOD_CURRENT, i);
      double high  = iHigh(_Symbol, PERIOD_CURRENT, i);
      double low   = iLow(_Symbol, PERIOD_CURRENT, i);

      if(close <= open) allBullish = false;
      if(close >= open) allBearish = false;
      if(high > highest) highest = high;
      if(low  < lowest)  lowest  = low;
   }

   if(!allBullish && !allBearish) return 0;

   double rangePoints = (highest - lowest) / g_point;
   if(rangePoints > InpMaxSequencePoints)
   {
      if(InpDebug)
         Print("STAR T11: Sequence range too large (", DoubleToString(rangePoints, 1), " points) – skipped");
      return 0;
   }

   if(allBullish)
   {
      if(InpDebug) Print("STAR T11: Valid BULLISH 4-candle sequence | Range: ", DoubleToString(rangePoints, 1), " points");
      return 1;
   }

   if(allBearish)
   {
      if(InpDebug) Print("STAR T11: Valid BEARISH 4-candle sequence | Range: ", DoubleToString(rangePoints, 1), " points");
      return -1;
   }
   return 0;
}

void OpenBuy()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double slPrice = iLow(_Symbol, PERIOD_CURRENT, 4);
   double sl = NormalizeDouble(slPrice, g_digits);

   double minDist = g_stopsLevel * SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if((ask - sl) < minDist)
      sl = NormalizeDouble(ask - minDist, g_digits);

   double riskPoints = (ask - sl) / g_point;
   if(riskPoints <= 0) return;

   double tp = NormalizeDouble(ask + (ask - sl), g_digits);
   double lot = CalculateLotSize(riskPoints);
   if(lot <= 0) return;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.price        = ask;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = InpSlippage;
   req.type         = ORDER_TYPE_BUY;
   req.type_filling = ORDER_FILLING_IOC;
   req.magic        = InpMagic;
   req.comment      = "T11 Buy 4C";

   if(OrderSend(req, res))
   {
      g_tradesToday++;
      if(InpDebug)
         Print("STAR T11: BUY opened | Lot=", DoubleToString(lot, 2),
               " | SL=", DoubleToString(sl, g_digits),
               " | TP=", DoubleToString(tp, g_digits),
               " | Risk pts=", DoubleToString(riskPoints, 1));
   }
   else if(InpDebug)
      Print("STAR T11: Buy failed. Error=", GetLastError());
}

void OpenSell()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slPrice = iHigh(_Symbol, PERIOD_CURRENT, 4);
   double sl = NormalizeDouble(slPrice, g_digits);

   double minDist = g_stopsLevel * SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if((sl - bid) < minDist)
      sl = NormalizeDouble(bid + minDist, g_digits);

   double riskPoints = (sl - bid) / g_point;
   if(riskPoints <= 0) return;

   double tp = NormalizeDouble(bid - (sl - bid), g_digits);
   double lot = CalculateLotSize(riskPoints);
   if(lot <= 0) return;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.volume       = lot;
   req.price        = bid;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = InpSlippage;
   req.type         = ORDER_TYPE_SELL;
   req.type_filling = ORDER_FILLING_IOC;
   req.magic        = InpMagic;
   req.comment      = "T11 Sell 4C";

   if(OrderSend(req, res))
   {
      g_tradesToday++;
      if(InpDebug)
         Print("STAR T11: SELL opened | Lot=", DoubleToString(lot, 2),
               " | SL=", DoubleToString(sl, g_digits),
               " | TP=", DoubleToString(tp, g_digits),
               " | Risk pts=", DoubleToString(riskPoints, 1));
   }
   else if(InpDebug)
      Print("STAR T11: Sell failed. Error=", GetLastError());
}

double CalculateLotSize(double riskPoints)
{
   if(riskPoints <= 0) return 0;

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * (InpRiskPercent / 100.0);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickValue <= 0 || tickSize <= 0) return 0;

   double pointValue = tickValue * (g_point / tickSize);
   if(pointValue <= 0) return 0;

   double lot = riskAmount / (riskPoints * pointValue);
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   lot = MathMax(minLot, MathMin(maxLot, lot));
   lot = NormalizeDouble(MathFloor(lot / lotStep) * lotStep, 2);
   return lot;
}

int CountPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      count++;
   }
   return count;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      req.action       = TRADE_ACTION_DEAL;
      req.position     = ticket;
      req.symbol       = _Symbol;
      req.volume       = PositionGetDouble(POSITION_VOLUME);
      req.deviation    = InpSlippage;
      req.type_filling = ORDER_FILLING_IOC;
      req.magic        = InpMagic;

      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         req.price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         req.type  = ORDER_TYPE_SELL;
      }
      else
      {
         req.price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         req.type  = ORDER_TYPE_BUY;
      }
      OrderSend(req, res);
   }
}

bool IsBusySession()
{
   MqlDateTime dt;
   TimeToStruct(TimeGMT(), dt);
   return (dt.hour >= InpStartHour && dt.hour < InpEndHour);
}

datetime GetDayStart(const datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   dt.hour = 0;
   dt.min  = 0;
   dt.sec  = 0;
   return StructToTime(dt);
}
//+------------------------------------------------------------------+
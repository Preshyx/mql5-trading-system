//+------------------------------------------------------------------+
//|                                                    STAR_DRTE.mq5 |
//| Dynamic Reverse Trail Engine - Crash Edition v4.0                |
//| Strict 1-point trailing Sell Stop + 150pt SL + 3sec force close  |
//+------------------------------------------------------------------+
#property copyright "Golden Edge"
#property version   "4.00"
#property strict
// Public portfolio edition: account-specific licence checks and identifiers removed.
#property description "STAR_DRTE v4: Strict trailing SellStop 929pts. On trigger set 150pt SL + force close after 3sec."
input double InpSellStopDistance = 929.0;
input double InpSL_Distance      = 150.0;
input int    InpMaxHoldSeconds   = 3;
input double InpLotSize          = 0.2;
input int    InpSlippage         = 150;
input int    InpMagic            = 202617;
input int    InpMaxSpread        = 300;
input bool   InpDebug            = true;

double g_point = 0;
int    g_digits = 0;
int    g_stopsLevel = 0;
double g_effectiveDist = 0;

ulong  g_ticketSellStop = 0;
ulong  g_ticketPos = 0;
datetime g_openTime = 0;
double g_lastTarget = 0;

int OnInit()
{
   g_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(g_point <= 0) g_point = 0.001;

   g_effectiveDist = MathMax(InpSellStopDistance, g_stopsLevel + 10);
   DeleteAllPending();
   CloseAllPositions();

   g_ticketSellStop = 0;
   g_ticketPos = 0;
   g_openTime = 0;
   g_lastTarget = 0;
   PlaceOrUpdateSellStop(true);

   if(InpDebug)
      Print("STAR_DRTE v4.00 ready | Dist=", g_effectiveDist, " | SL after trigger=", InpSL_Distance, " | MaxHold=", InpMaxHoldSeconds, "s");

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   DeleteAllPending();
}

void OnTick()
{
   if(g_ticketPos > 0)
   {
      ManageOpenTrade();
      return;
   }

   DetectFill();

   // A fill may have been detected above. Do not place another pending
   // order while the newly opened position is being managed.
   if(g_ticketPos > 0) return;

   PlaceOrUpdateSellStop(false);
}

void PlaceOrUpdateSellStop(bool force)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double target = NormalizeDouble(bid - g_effectiveDist * g_point, g_digits);

   if(!force && g_ticketSellStop > 0 && OrderSelect(g_ticketSellStop))
   {
      double curPrice = OrderGetDouble(ORDER_PRICE_OPEN);
      if(MathAbs(curPrice - target) < g_point * 1.5)
         return;
   }

   if(g_ticketSellStop > 0)
   {
      DeletePending(g_ticketSellStop);
      g_ticketSellStop = 0;
   }

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = InpLotSize;
   req.type         = ORDER_TYPE_SELL_STOP;
   req.price        = target;
   req.deviation    = InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ORDER_FILLING_RETURN;
   req.type_time    = ORDER_TIME_GTC;
   req.comment      = "DRTE_SS";

   if(OrderSend(req, res) && res.order > 0)
   {
      g_ticketSellStop = res.order;
      g_lastTarget = target;
      if(InpDebug && force)
         Print("STAR_DRTE: SellStop placed @ ", DoubleToString(target, g_digits));
   }
   else if(InpDebug)
      Print("STAR_DRTE: SellStop failed @ ", DoubleToString(target, g_digits), " Err=", GetLastError());
}

void DetectFill()
{
   if(g_ticketPos > 0) return;

   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_SELL) continue;

      g_ticketPos = ticket;
      g_openTime = TimeCurrent();
      g_ticketSellStop = 0;

      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = NormalizeDouble(entry + InpSL_Distance * g_point, g_digits);
      SetStopLoss(ticket, sl);

      if(InpDebug)
         Print("STAR_DRTE: SELL FILLED #", ticket, " Entry=", DoubleToString(entry, g_digits),
               " | SL set to ", DoubleToString(sl, g_digits), " | Force close in ", InpMaxHoldSeconds, "s");
      break;
   }
}

void ManageOpenTrade()
{
   if(!PositionSelectByTicket(g_ticketPos))
   {
      g_ticketPos = 0;
      g_openTime = 0;
      PlaceOrUpdateSellStop(true);
      return;
   }

   if(TimeCurrent() - g_openTime >= InpMaxHoldSeconds)
   {
      if(InpDebug) Print("STAR_DRTE: MAX HOLD reached → FORCE CLOSE #", g_ticketPos);
      ClosePosition(g_ticketPos);
      g_ticketPos = 0;
      g_openTime = 0;
      PlaceOrUpdateSellStop(true);
   }
}

void SetStopLoss(ulong ticket, double sl)
{
   if(!PositionSelectByTicket(ticket)) return;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action   = TRADE_ACTION_SLTP;
   req.position = ticket;
   req.symbol   = _Symbol;
   req.sl       = sl;
   req.tp       = 0;
   req.magic    = InpMagic;
   OrderSend(req, res);
}

void ClosePosition(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_DEAL;
   req.position     = ticket;
   req.symbol       = _Symbol;
   req.volume       = PositionGetDouble(POSITION_VOLUME);
   req.type         = ORDER_TYPE_BUY;
   req.price        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   req.deviation    = InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ORDER_FILLING_IOC;

   for(int i=0; i<5; i++)
   {
      if(OrderSend(req, res)) break;
      Sleep(80);
   }
}

void DeletePending(ulong ticket)
{
   if(ticket == 0) return;
   if(!OrderSelect(ticket)) return;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);
   req.action = TRADE_ACTION_REMOVE;
   req.order  = ticket;
   req.magic  = InpMagic;
   OrderSend(req, res);
}

void DeleteAllPending()
{
   for(int i = OrdersTotal()-1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(!OrderSelect(t)) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      DeletePending(t);
   }
   g_ticketSellStop = 0;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ClosePosition(t);
   }
   g_ticketPos = 0;
}
//+------------------------------------------------------------------+
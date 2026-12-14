//+------------------------------------------------------------------+
//|                                                    STAR_DRTE.mq5 |
//| Dynamic Reverse Trail Engine - Crash Edition                     |
//| Only Sell Stop | Trail 929 points | Hold 1 minute then close     |
//| Target: Deriv Crash 500 Index | M1                               |
//+------------------------------------------------------------------+
#property copyright "Golden Edge"
#property version   "2.00"
#property strict
// Public portfolio edition: account-specific licence checks and identifiers removed.
#property description "STAR_DRTE v2: Sell-only Crash catcher. Trailing Sell Stop 929 pts. Hold 1 min then close & re-place."

//--- Inputs
input group "=== Core Settings ==="
input double InpSellStopDistance  = 929.0;    // Sell Stop distance below price (points)
input int    InpHoldSeconds       = 60;       // How long to hold the Sell after activation (seconds)
input double InpLotSize           = 0.2;      // Lot size
input int    InpSlippage          = 80;       // Slippage (points)
input int    InpMagic             = 202614;   // Magic number

input group "=== Filters ==="
input int    InpMaxSpread         = 200;      // Max allowed spread (points)
input bool   InpUseDailyLossLimit = true;     // Enable daily loss limit
input double InpMaxDailyLossPct   = 10.0;     // Max daily loss (% of balance)

input group "=== Debug ==="
input bool   InpDebug             = true;     // Enable debug prints

//--- Globals
double   g_point             = 0.0;
int      g_digits            = 0;
int      g_stopsLevel        = 0;
ulong    g_ticketSellStop    = 0;
ulong    g_ticketPosition    = 0;
datetime g_positionOpenTime  = 0;
datetime g_lastTradeDay      = 0;
double   g_dayStartBalance   = 0.0;
bool     g_tradingEnabled    = true;
double   g_effectiveDistance = 0.0;

//+------------------------------------------------------------------+
int OnInit()
{
   g_point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   g_stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

   if(g_point <= 0) g_point = 0.001;

   // Respect broker minimum stop level
   g_effectiveDistance = MathMax(InpSellStopDistance, (double)g_stopsLevel + 5.0);

   g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   g_lastTradeDay    = GetDayStart(TimeCurrent());
   g_tradingEnabled  = true;

   // Clean previous orders/positions
   DeleteAllPending();
   CloseAllPositions();

   // Place first Sell Stop
   PlaceSellStop();

   if(InpDebug)
   {
      Print("STAR_DRTE v2.00 initialized | Symbol=", _Symbol);
      Print("Point=", DoubleToString(g_point, 5),
            " | StopsLevel=", g_stopsLevel,
            " | Effective SellStop Distance=", DoubleToString(g_effectiveDistance, 1), " points");
   }

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   DeleteAllPending();
   if(InpDebug) Print("STAR_DRTE deinitialized");
}

//+------------------------------------------------------------------+
void OnTick()
{
   //--- Daily reset
   datetime today = GetDayStart(TimeCurrent());
   if(today != g_lastTradeDay)
   {
      g_lastTradeDay    = today;
      g_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      g_tradingEnabled  = true;
      if(InpDebug) Print("STAR_DRTE: New day – counters reset");
   }

   if(!g_tradingEnabled) return;

   //--- Daily loss protection
   if(InpUseDailyLossLimit)
   {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      double lossPct = 0;
      if(g_dayStartBalance > 0)
         lossPct = (g_dayStartBalance - equity) / g_dayStartBalance * 100.0;

      if(lossPct >= InpMaxDailyLossPct)
      {
         g_tradingEnabled = false;
         CloseAllPositions();
         DeleteAllPending();
         if(InpDebug) Print("STAR_DRTE: Daily loss limit hit – trading halted");
         return;
      }
   }

   //--- Spread filter
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpread) return;

   //--- Main logic
   ManageOpenPosition();
   ManageSellStop();
   CheckForFill();
}

void PlaceSellStop()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sellStopPrice = NormalizeDouble(bid - g_effectiveDistance * g_point, g_digits);

   if(g_ticketSellStop == 0 || !OrderSelect(g_ticketSellStop))
      g_ticketSellStop = CreateSellStop(sellStopPrice);
   else
   {
      double currentPrice = OrderGetDouble(ORDER_PRICE_OPEN);
      if(MathAbs(currentPrice - sellStopPrice) > g_point * 20)
         ModifySellStop(sellStopPrice);
   }
}

void ManageSellStop()
{
   if(g_ticketPosition > 0 && PositionSelectByTicket(g_ticketPosition))
      return;
   PlaceSellStop();
}

ulong CreateSellStop(double price)
{
   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action       = TRADE_ACTION_PENDING;
   req.symbol       = _Symbol;
   req.volume       = InpLotSize;
   req.type         = ORDER_TYPE_SELL_STOP;
   req.price        = NormalizeDouble(price, g_digits);
   req.deviation    = InpSlippage;
   req.magic        = InpMagic;
   req.type_filling = ORDER_FILLING_RETURN;
   req.type_time    = ORDER_TIME_GTC;
   req.comment      = "DRTE SellStop";

   if(OrderSend(req, res) && res.order > 0)
   {
      if(InpDebug)
         Print("STAR_DRTE: Sell Stop placed @ ", DoubleToString(price, g_digits), " | Ticket=", res.order);
      return res.order;
   }

   if(InpDebug)
      Print("STAR_DRTE: Failed to place Sell Stop @ ", DoubleToString(price, g_digits),
            " | Error=", GetLastError(), " | Retcode=", res.retcode);
   return 0;
}

bool ModifySellStop(double newPrice)
{
   if(g_ticketSellStop == 0 || !OrderSelect(g_ticketSellStop)) return false;

   MqlTradeRequest req;
   MqlTradeResult  res;
   ZeroMemory(req);
   ZeroMemory(res);

   req.action = TRADE_ACTION_MODIFY;
   req.order  = g_ticketSellStop;
   req.price  = NormalizeDouble(newPrice, g_digits);
   req.magic  = InpMagic;

   bool ok = OrderSend(req, res);
   if(ok && InpDebug)
      Print("STAR_DRTE: Sell Stop trailed → ", DoubleToString(newPrice, g_digits));
   return ok;
}

void CheckForFill()
{
   if(g_ticketPosition > 0 && PositionSelectByTicket(g_ticketPosition))
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_SELL) continue;

      g_ticketPosition   = ticket;
      g_positionOpenTime = TimeCurrent();
      g_ticketSellStop   = 0;

      if(InpDebug)
         Print("STAR_DRTE: Sell activated | Ticket=", ticket,
               " | Entry=", DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN), g_digits),
               " | Will close after ", InpHoldSeconds, " seconds");
      break;
   }
}

void ManageOpenPosition()
{
   if(g_ticketPosition == 0) return;

   if(!PositionSelectByTicket(g_ticketPosition))
   {
      g_ticketPosition   = 0;
      g_positionOpenTime = 0;
      PlaceSellStop();
      return;
   }

   if(TimeCurrent() - g_positionOpenTime >= InpHoldSeconds)
   {
      if(InpDebug)
         Print("STAR_DRTE: Hold time reached – closing Sell #", g_ticketPosition);

      ClosePosition(g_ticketPosition);
      g_ticketPosition   = 0;
      g_positionOpenTime = 0;
      PlaceSellStop();
   }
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
   req.deviation    = InpSlippage;
   req.type_filling = ORDER_FILLING_IOC;
   req.magic        = InpMagic;
   req.price        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   req.type         = ORDER_TYPE_BUY;

   if(OrderSend(req, res))
   {
      if(InpDebug)
         Print("STAR_DRTE: Position #", ticket, " closed successfully");
   }
   else if(InpDebug)
      Print("STAR_DRTE: Failed to close position #", ticket, " | Error=", GetLastError());
}

void DeleteAllPending()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(!OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      req.action = TRADE_ACTION_REMOVE;
      req.order  = ticket;
      req.magic  = InpMagic;
      OrderSend(req, res);
   }
   g_ticketSellStop = 0;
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

      ClosePosition(ticket);
   }
   g_ticketPosition = 0;
}

datetime GetDayStart(const datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   return StructToTime(dt);
}
//+------------------------------------------------------------------+
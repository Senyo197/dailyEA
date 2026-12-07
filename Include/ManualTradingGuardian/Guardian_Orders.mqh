#ifndef __MANUAL_TRADING_GUARDIAN_ORDERS__
#define __MANUAL_TRADING_GUARDIAN_ORDERS__

#include <Trade/Trade.mqh>

bool GuardianIsPendingOrderType(ENUM_ORDER_TYPE type)
{
   return type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_SELL_LIMIT ||
          type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_SELL_STOP ||
          type == ORDER_TYPE_BUY_STOP_LIMIT || type == ORDER_TYPE_SELL_STOP_LIMIT;
}

bool GuardianIsManualOrderReason(long reason)
{
   return reason == ORDER_REASON_CLIENT || reason == ORDER_REASON_MOBILE ||
          reason == ORDER_REASON_WEB;
}

// Read the originating order from the active pool or history. A fill can arrive
// before its ORDER_ADD transaction, so approval is derived from order properties.
bool GuardianReadOrderOrigin(ulong ticket, ENUM_ORDER_TYPE &type,
                             long &reason, datetime &setupTime, string &symbol)
{
   bool active = OrderSelect(ticket);
   if(!active && !HistoryOrderSelect(ticket))
      return false;

   type = (ENUM_ORDER_TYPE)(active ? OrderGetInteger(ORDER_TYPE) :
                                     HistoryOrderGetInteger(ticket, ORDER_TYPE));
   reason = active ? OrderGetInteger(ORDER_REASON) :
                     HistoryOrderGetInteger(ticket, ORDER_REASON);
   setupTime = (datetime)(active ? OrderGetInteger(ORDER_TIME_SETUP) :
                                  HistoryOrderGetInteger(ticket, ORDER_TIME_SETUP));
   symbol = active ? OrderGetString(ORDER_SYMBOL) :
                     HistoryOrderGetString(ticket, ORDER_SYMBOL);
   return true;
}

bool GuardianPendingPlacementAllowed(datetime setupTime, string symbol)
{
   if(!EnforcePendingOrderWindows2And5)
      return GuardianEntryTimeAllowed(setupTime, symbol);

   datetime setupGMT = GuardianServerToGMT(setupTime);
   int minutes = GuardianMinutesOfDay(setupGMT);
   bool inWindow2 = EnableWindow2 && GuardianTimeInsideWindow(
      minutes, Window2StartHour, Window2StartMinute, Window2EndHour, Window2EndMinute);
   bool inWindow5 = EnableWindow5 && GuardianTimeInsideWindow(
      minutes, Window5StartHour, Window5StartMinute, Window5EndHour, Window5EndMinute);

   if(!inWindow2 && !inWindow5)
      return false;
   if(!GuardianIsInsideWeeklyTradingPeriod(setupGMT, symbol))
      return false;
   if(inWindow5 && GuardianUSCongressAndPresidentialElectionDayActive(setupTime))
      return false;
   if(GuardianFullDayNewsBlackoutActive(setupTime) ||
      GuardianUSBankHolidayBlackoutActive(setupTime) ||
      GuardianFOMCMinutesWindowBlockActive(setupTime))
      return false;
   datetime release = 0;
   return !GuardianHighImpactNewsDelayActive(setupTime, release, symbol);
}

// Once correctly placed, a pending order may fill after its entry window.
// Calendar blackouts and the news wait still apply at execution.
bool GuardianPendingFillAllowed(datetime fillTime, datetime setupTime, string symbol)
{
   if(!GuardianPendingPlacementAllowed(setupTime, symbol))
      return false;
   if(GuardianFullDayNewsBlackoutActive(fillTime) ||
      GuardianUSBankHolidayBlackoutActive(fillTime) ||
      GuardianFOMCMinutesWindowBlockActive(fillTime))
      return false;
   if(GuardianUSCongressAndPresidentialElectionDayActive(fillTime) &&
      GuardianMinutesOfDay(GuardianServerToGMT(fillTime)) >
         Window2EndHour * 60 + Window2EndMinute)
      return false;
   datetime release = 0;
   return !GuardianHighImpactNewsDelayActive(fillTime, release, symbol);
}

void GuardianReviewPendingOrder(ulong ticket, CTrade &trade)
{
   if(ticket == 0 || !OrderSelect(ticket))
      return;
   ENUM_ORDER_TYPE type = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
   if(!GuardianIsPendingOrderType(type) ||
      !GuardianIsManualOrderReason(OrderGetInteger(ORDER_REASON)) ||
      OrderGetString(ORDER_SYMBOL) != _Symbol)
      return;

   datetime setupTime = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
   if(GuardianPendingPlacementAllowed(setupTime, _Symbol) && !TradingLockActive &&
      !GuardianPairLossLimitReached(_Symbol, setupTime))
      return;

   ResetLastError();
   if(!trade.OrderDelete(ticket))
      Print("GUARDIAN: FAILED TO DELETE UNAUTHORIZED PENDING ORDER #", ticket,
            " | Retcode=", trade.ResultRetcode(), " | Error=", GetLastError());
   else
      Print("GUARDIAN: UNAUTHORIZED PENDING ORDER DELETED | Ticket=", ticket,
            " | Placed=", TimeToString(GuardianServerToGMT(setupTime),
                                       TIME_DATE | TIME_SECONDS), " GMT+0");
}

void GuardianReviewActivePendingOrders(CTrade &trade)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
      GuardianReviewPendingOrder(OrderGetTicket(i), trade);
}

//==================================================
// DELETE PENDING ORDERS
//==================================================

void GuardianDeletePendingOrders(
   CTrade &trade
)
{
   int total =
      OrdersTotal();

   for(int i = total - 1;
       i >= 0;
       i--)
   {
      ulong ticket =
         OrderGetTicket(i);

      if(ticket == 0)
         continue;

      ENUM_ORDER_TYPE type =
         (ENUM_ORDER_TYPE)
         OrderGetInteger(
            ORDER_TYPE
         );

      bool pending = false;

      switch(type)
      {
         case ORDER_TYPE_BUY_LIMIT:
         case ORDER_TYPE_SELL_LIMIT:
         case ORDER_TYPE_BUY_STOP:
         case ORDER_TYPE_SELL_STOP:
         case ORDER_TYPE_BUY_STOP_LIMIT:
         case ORDER_TYPE_SELL_STOP_LIMIT:

            pending = true;
            break;
      }

      if(!pending)
         continue;

      ResetLastError();

      if(!trade.OrderDelete(ticket))
      {
         Print(
            "GUARDIAN: FAILED TO DELETE PENDING ORDER #",
            ticket,
            " | Retcode=",
            trade.ResultRetcode(),
            " | Description=",
            trade.ResultRetcodeDescription(),
            " | Error=",
            GetLastError()
         );
      }
      else
      {
         Print(
            "GUARDIAN: PENDING ORDER #",
            ticket,
            " DELETED."
         );
      }
   }
}

#endif

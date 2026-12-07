#ifndef __MANUAL_TRADING_GUARDIAN_ENTRY_LIMITS__
#define __MANUAL_TRADING_GUARDIAN_ENTRY_LIMITS__

#include "Guardian_History.mqh"
#include "Guardian_Toggles.mqh"
#include "Guardian_TradingWindows.mqh"

// A symbol is locked for the remainder of an entry window after
// one actual SL or two negative manual closes.
input int MaxActualStopLossesPerPairPerEntryWindow = 1;
input int MaxNegativeManualClosesPerPairPerEntryWindow = 2;

// Window 3 permits one manual entry per symbol before the split and
// one from the split onward. Entries exactly at the split use period two.
input int Window3TradeSplitHour = 13;
input int Window3TradeSplitMinute = 50;

bool GuardianBuildEntryWindowBounds(
   datetime when,
   int startHour,
   int startMinute,
   int endHour,
   int endMinute,
   datetime &windowStart,
   datetime &windowEnd
)
{
   MqlDateTime startTime;
   MqlDateTime endTime;

   TimeToStruct(
      when,
      startTime
   );

   endTime = startTime;

   startTime.hour = startHour;
   startTime.min  = startMinute;
   startTime.sec  = 0;

   endTime.hour = endHour;
   endTime.min  = endMinute;
   endTime.sec  = 59;

   windowStart =
      StructToTime(startTime);

   windowEnd =
      StructToTime(endTime);

   return true;
}

bool GuardianGetEntryWindowBounds(
   datetime when,
   datetime &windowStart,
   datetime &windowEnd
)
{
   int startHours[5] = {
      Window1StartHour, Window2StartHour, Window3StartHour,
      Window4StartHour, Window5StartHour
   };
   int startMinutes[5] = {
      Window1StartMinute, Window2StartMinute, Window3StartMinute,
      Window4StartMinute, Window5StartMinute
   };
   int endHours[5] = {
      Window1EndHour, Window2EndHour, Window3EndHour,
      Window4EndHour, Window5EndHour
   };
   int endMinutes[5] = {
      Window1EndMinute, Window2EndMinute, Window3EndMinute,
      Window4EndMinute, Window5EndMinute
   };

   int currentMinutes = GuardianMinutesOfDay(when);

   for(int i = 0; i < 5; i++)
   {
      if(!GuardianTimeInsideWindow(
            currentMinutes,
            startHours[i], startMinutes[i],
            endHours[i], endMinutes[i]
         ))
         continue;

      return GuardianBuildEntryWindowBounds(
         when,
         startHours[i], startMinutes[i],
         endHours[i], endMinutes[i],
         windowStart, windowEnd
      );
   }

   return false;
}

bool GuardianGetWindow3TradeSegmentBounds(
   datetime entryTime,
   datetime &segmentStart,
   datetime &segmentEnd
)
{
   int currentMinutes =
      GuardianMinutesOfDay(entryTime);

   if(!GuardianTimeInsideWindow(
         currentMinutes,
         Window3StartHour,
         Window3StartMinute,
         Window3EndHour,
         Window3EndMinute
      ))
   {
      return false;
   }

   int window3StartMinutes =
      (Window3StartHour * 60) +
      Window3StartMinute;

   int window3EndMinutes =
      (Window3EndHour * 60) +
      Window3EndMinute;

   int splitMinutes =
      (Window3TradeSplitHour * 60) +
      Window3TradeSplitMinute;

   if(
      splitMinutes <= window3StartMinutes ||
      splitMinutes > window3EndMinutes
   )
   {
      return false;
   }

   datetime windowStart = 0;
   datetime windowEnd = 0;

   GuardianBuildEntryWindowBounds(
      entryTime,
      Window3StartHour,
      Window3StartMinute,
      Window3EndHour,
      Window3EndMinute,
      windowStart,
      windowEnd
   );

   MqlDateTime splitTime;

   TimeToStruct(entryTime, splitTime);

   splitTime.hour = Window3TradeSplitHour;
   splitTime.min = Window3TradeSplitMinute;
   splitTime.sec = 0;

   datetime splitAt = StructToTime(splitTime);

   if(entryTime < splitAt)
   {
      segmentStart = windowStart;
      segmentEnd = splitAt - 1;
   }
   else
   {
      segmentStart = splitAt;
      segmentEnd = windowEnd;
   }

   return true;
}

bool GuardianWindow3TradeLimitExceeded(
   string symbol,
   datetime entryTime
)
{
   if(!EnableWindow3TradeSplitLimit)
      return false;

   datetime segmentStart = 0;
   datetime segmentEnd = 0;

   if(!GuardianGetWindow3TradeSegmentBounds(
         entryTime,
         segmentStart,
         segmentEnd
      ))
   {
      return false;
   }

   ResetLastError();

   if(!HistorySelect(segmentStart, entryTime))
   {
      Print(
         "GUARDIAN: CANNOT VERIFY WINDOW 3 TRADE LIMIT | Error=",
         GetLastError()
      );

      return false;
   }

   int manualEntries = 0;
   int totalDeals = HistoryDealsTotal();

   for(int i = 0;
       i < totalDeals;
       i++)
   {
      ulong dealTicket = HistoryDealGetTicket(i);

      if(dealTicket == 0)
         continue;

      long entry = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);

      if(entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_INOUT)
         continue;

      if(HistoryDealGetString(dealTicket, DEAL_SYMBOL) != symbol)
         continue;

      long reason = HistoryDealGetInteger(dealTicket, DEAL_REASON);

      if(!GuardianIsManualDealReason(reason))
         continue;

      manualEntries++;

      if(manualEntries > 1)
      {
         Print(
            "GUARDIAN: WINDOW 3 TRADE LIMIT REACHED | Symbol=",
            symbol,
            " | Segment=",
            TimeToString(segmentStart, TIME_DATE | TIME_MINUTES),
            " - ",
            TimeToString(segmentEnd, TIME_MINUTES)
         );

         return true;
      }
   }

   return false;
}

bool GuardianPairLossLimitReached(
   string symbol,
   datetime entryTime
)
{
   if(!EnforcePairLossLimitPerEntryWindow)
      return false;

   datetime windowStart = 0;
   datetime windowEnd = 0;
   if(!GuardianGetEntryWindowBounds(entryTime, windowStart, windowEnd))
      return false;

   int exempt = 0;
   int negativeStops = 0;
   int actualSLs = GuardianCountSLHits(windowStart, exempt, false,
                                       negativeStops, entryTime, symbol);
   int negativeCloses =
      GuardianCountNegativeManualCloses(windowStart, entryTime, symbol) +
      negativeStops;

   if(EnableActualStopLossPairLimit &&
      MaxActualStopLossesPerPairPerEntryWindow > 0 &&
      actualSLs >= MaxActualStopLossesPerPairPerEntryWindow)
   {
      Print("GUARDIAN: PAIR LOSS LIMIT REACHED | Symbol=", symbol,
            " | Reason=Actual SL | Count=", actualSLs,
            " | Window=", TimeToString(windowStart, TIME_DATE | TIME_MINUTES),
            " - ", TimeToString(windowEnd, TIME_MINUTES));
      return true;
   }

   if(EnableNegativeManualClosePairLimit &&
      MaxNegativeManualClosesPerPairPerEntryWindow > 0 &&
      negativeCloses >= MaxNegativeManualClosesPerPairPerEntryWindow)
   {
      Print("GUARDIAN: PAIR LOSS LIMIT REACHED | Symbol=", symbol,
            " | Reason=Negative closes | Count=", negativeCloses,
            " | Window=", TimeToString(windowStart, TIME_DATE | TIME_MINUTES),
            " - ", TimeToString(windowEnd, TIME_MINUTES));
      return true;
   }

   return false;
}

#endif

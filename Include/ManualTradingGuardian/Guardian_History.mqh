#ifndef __MANUAL_TRADING_GUARDIAN_HISTORY__
#define __MANUAL_TRADING_GUARDIAN_HISTORY__

#include "Guardian_Time.mqh"
#include "Guardian_TradingWindows.mqh"

//==================================================
// MANUAL DEAL REASON
//==================================================

bool GuardianIsManualDealReason(
   long reason
)
{
   return (
      reason == DEAL_REASON_CLIENT ||
      reason == DEAL_REASON_MOBILE ||
      reason == DEAL_REASON_WEB
   );
}

//==================================================
// CHECK WHETHER POSITION ID ALREADY EXISTS
//==================================================

bool GuardianPositionIDExists(
   ulong positionID,
   ulong &ids[]
)
{
   int size =
      ArraySize(ids);

   for(int i = 0; i < size; i++)
   {
      if(ids[i] == positionID)
         return true;
   }

   return false;
}

//==================================================
// GET ORIGINAL ENTRY INFORMATION
//==================================================

bool GuardianGetEntryInfoForPosition(
   ulong positionID,
   double &entryPrice,
   ENUM_DEAL_TYPE &positionType,
   datetime &entryTime
)
{
   entryPrice   = 0.0;
   positionType = WRONG_VALUE;
   entryTime    = 0;

   if(positionID == 0)
      return false;

   ResetLastError();

   if(!HistorySelectByPosition(positionID))
   {
      Print(
         "GUARDIAN: HistorySelectByPosition failed | ",
         "Position ID=",
         positionID,
         " | Error=",
         GetLastError()
      );

      return false;
   }

   datetime earliest =
      D'2099.12.31 23:59:59';

   bool found = false;

   int totalDeals =
      HistoryDealsTotal();

   for(int i = 0; i < totalDeals; i++)
   {
      ulong dealTicket =
         HistoryDealGetTicket(i);

      if(dealTicket == 0)
         continue;

      long entry =
         HistoryDealGetInteger(
            dealTicket,
            DEAL_ENTRY
         );

      if(
         entry != DEAL_ENTRY_IN &&
         entry != DEAL_ENTRY_INOUT
      )
      {
         continue;
      }

      datetime dealTime =
         (datetime)
         HistoryDealGetInteger(
            dealTicket,
            DEAL_TIME
         );

      if(dealTime < earliest)
      {
         earliest = dealTime;
         entryTime = dealTime;

         entryPrice =
            HistoryDealGetDouble(
               dealTicket,
               DEAL_PRICE
            );

         positionType =
            (ENUM_DEAL_TYPE)
            HistoryDealGetInteger(
               dealTicket,
               DEAL_TYPE
            );

         found = true;
      }
   }

   return found;
}

//==================================================
// DETERMINE WHETHER SL WAS EXEMPT
//==================================================

bool GuardianIsExemptSL(
   ulong dealTicket,
   ulong positionID,
   datetime &originalEntryTime
)
{
   double entryPrice = 0.0;

   ENUM_DEAL_TYPE positionType;

   originalEntryTime = 0;

   if(!GuardianGetEntryInfoForPosition(
         positionID,
         entryPrice,
         positionType,
         originalEntryTime
      ))
   {
      Print(
         "GUARDIAN: Could not determine original entry | ",
         "Position ID=",
         positionID,
         " | SL Deal=",
         dealTicket
      );

      return false;
   }

   double closePrice =
      HistoryDealGetDouble(
         dealTicket,
         DEAL_PRICE
      );

   if(
      entryPrice <= 0.0 ||
      closePrice <= 0.0
   )
   {
      return false;
   }

   // BUY
   if(positionType == DEAL_TYPE_BUY)
   {
      if(closePrice >= entryPrice)
      {
         Print(
            "GUARDIAN: BUY SL EXEMPT | ",
            "Position ID=",
            positionID,
            " | Entry=",
            DoubleToString(
               entryPrice,
               _Digits
            ),
            " | Close=",
            DoubleToString(
               closePrice,
               _Digits
            )
         );

         return true;
      }
   }

   // SELL
   if(positionType == DEAL_TYPE_SELL)
   {
      if(closePrice <= entryPrice)
      {
         Print(
            "GUARDIAN: SELL SL EXEMPT | ",
            "Position ID=",
            positionID,
            " | Entry=",
            DoubleToString(
               entryPrice,
               _Digits
            ),
            " | Close=",
            DoubleToString(
               closePrice,
               _Digits
            )
         );

         return true;
      }
   }

   return false;
}

//==================================================
// COUNT REAL STOP-LOSS EVENTS
//==================================================

datetime GuardianOriginalEntryWindowStart(datetime entryTime)
{
   int minutes = GuardianMinutesOfDay(entryTime);
   int startHours[5] = {Window1StartHour, Window2StartHour,
                        Window3StartHour, Window4StartHour, Window5StartHour};
   int startMinutes[5] = {Window1StartMinute, Window2StartMinute,
                          Window3StartMinute, Window4StartMinute, Window5StartMinute};
   int endHours[5] = {Window1EndHour, Window2EndHour,
                      Window3EndHour, Window4EndHour, Window5EndHour};
   int endMinutes[5] = {Window1EndMinute, Window2EndMinute,
                        Window3EndMinute, Window4EndMinute, Window5EndMinute};

   for(int i = 0; i < 5; i++)
   {
      if(!GuardianTimeInsideWindow(minutes, startHours[i], startMinutes[i],
                                   endHours[i], endMinutes[i]))
         continue;

      MqlDateTime t;
      TimeToStruct(entryTime, t);
      t.hour = startHours[i];
      t.min = startMinutes[i];
      t.sec = 0;
      return StructToTime(t);
   }
   return 0;
}

// A single SL is a negative close only if its position shared the
// entry window with another manual position while both were open.
bool GuardianWindowHadConcurrentEntries(string symbol,
                                        datetime windowStart,
                                        datetime stopTime,
                                        ulong focusPositionID = 0)
{
   if(windowStart <= 0 || !HistorySelect(windowStart, stopTime))
      return false;

   ulong ids[];
   long opened[];
   long closed[];
   double remaining[];
   for(int i = 0; i < HistoryDealsTotal(); i++)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != symbol)
         continue;

      ulong id = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      if(id == 0)
         continue;

      long entry = HistoryDealGetInteger(deal, DEAL_ENTRY);
      long reason = HistoryDealGetInteger(deal, DEAL_REASON);
      int index = -1;
      for(int j = 0; j < ArraySize(ids); j++)
         if(ids[j] == id)
         {
            index = j;
            break;
         }

      if(index < 0)
      {
         index = ArraySize(ids);
         ArrayResize(ids, index + 1);
         ArrayResize(opened, index + 1);
         ArrayResize(closed, index + 1);
         ArrayResize(remaining, index + 1);
         ids[index] = id;
         opened[index] = 0;
         closed[index] = 0;
         remaining[index] = 0.0;
      }

      datetime at = (datetime)HistoryDealGetInteger(deal, DEAL_TIME);
      long atMsc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
      if(atMsc <= 0)
         atMsc = (long)at * 1000;
      if((entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT) &&
         GuardianIsManualDealReason(reason) &&
         GuardianOriginalEntryWindowStart(at) == windowStart &&
         (opened[index] == 0 || atMsc < opened[index]))
         opened[index] = atMsc;
      if((entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT) &&
         opened[index] > 0)
         remaining[index] += HistoryDealGetDouble(deal, DEAL_VOLUME);
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY ||
         entry == DEAL_ENTRY_INOUT)
      {
         remaining[index] -= HistoryDealGetDouble(deal, DEAL_VOLUME);
         if(remaining[index] <= 0.0000001)
            closed[index] = atMsc;
      }
   }

   for(int i = 0; i < ArraySize(ids); i++)
   {
      if(opened[i] == 0)
         continue;
      for(int j = i + 1; j < ArraySize(ids); j++)
      {
         if(opened[j] == 0)
            continue;
         if(focusPositionID != 0 && ids[i] != focusPositionID &&
            ids[j] != focusPositionID)
            continue;
         if((closed[i] == 0 || closed[i] >= opened[j]) &&
            (closed[j] == 0 || closed[j] >= opened[i]))
            return true;
      }
   }
   return false;
}

int GuardianCountSLHits(
   datetime fromTime,
   int &exemptCount,
   bool requireOriginalEntryInPeriod,
   int &negativeSLs,
   datetime untilTime = 0,
   string symbolFilter = ""
)
{
   exemptCount = 0;
   negativeSLs = 0;
   if(untilTime <= 0)
      untilTime = TimeCurrent();

   ResetLastError();

   if(!HistorySelect(
         fromTime,
         untilTime
      ))
   {
      Print(
         "GUARDIAN: HistorySelect failed. Error=",
         GetLastError()
      );

      return 0;
   }

   ulong countedPositions[];
   ulong exemptPositions[];

   string groupSymbols[];
   datetime groupWindows[];
   datetime groupSeconds[];
   ulong groupUngroupedIDs[];
   int groupCounts[];
   double groupPlannedLosses[];
   bool groupRisksKnown[];

   int losses = 0;

   int totalDeals =
      HistoryDealsTotal();

   for(int i = 0; i < totalDeals; i++)
   {
      ulong dealTicket =
         HistoryDealGetTicket(i);

      if(dealTicket == 0)
         continue;

      long entryType =
         HistoryDealGetInteger(
            dealTicket,
            DEAL_ENTRY
         );

      if(
         entryType != DEAL_ENTRY_OUT &&
         entryType != DEAL_ENTRY_OUT_BY &&
         entryType != DEAL_ENTRY_INOUT
      )
      {
         continue;
      }

      long reason =
         HistoryDealGetInteger(
            dealTicket,
            DEAL_REASON
         );

      // ONLY REAL SL
      if(reason != DEAL_REASON_SL)
         continue;

      ulong positionID =
         (ulong)
         HistoryDealGetInteger(
            dealTicket,
            DEAL_POSITION_ID
         );

      if(positionID == 0)
         continue;

      string dealSymbol = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
      if(symbolFilter != "" && dealSymbol != symbolFilter)
         continue;

      datetime stopSecond = (datetime)HistoryDealGetInteger(
         dealTicket, DEAL_TIME);
      double stopPrice = HistoryDealGetDouble(dealTicket, DEAL_SL);
      double stopVolume = HistoryDealGetDouble(dealTicket, DEAL_VOLUME);

      if(
         GuardianPositionIDExists(
            positionID,
            countedPositions
         )
      )
      {
         continue;
      }

      if(
         GuardianPositionIDExists(
            positionID,
            exemptPositions
         )
      )
      {
         continue;
      }

      datetime originalEntryTime = 0;

      bool exempt =
         GuardianIsExemptSL(
            dealTicket,
            positionID,
            originalEntryTime
         );

      double entryPrice = 0.0;
      ENUM_DEAL_TYPE positionType = WRONG_VALUE;
      datetime confirmedEntryTime = 0;
      bool hasEntry = GuardianGetEntryInfoForPosition(
         positionID, entryPrice, positionType, confirmedEntryTime);

      // Restore selected history.
      HistorySelect(
         fromTime,
         untilTime
      );

      if(
         requireOriginalEntryInPeriod &&
         originalEntryTime < fromTime
      )
      {
         continue;
      }

      if(exempt)
      {
         int exemptSize =
            ArraySize(
               exemptPositions
            );

         ArrayResize(
            exemptPositions,
            exemptSize + 1
         );

         exemptPositions[
            exemptSize
         ] = positionID;

         exemptCount++;

         continue;
      }

      int lossSize =
         ArraySize(
            countedPositions
         );

      ArrayResize(
         countedPositions,
         lossSize + 1
      );

      countedPositions[
         lossSize
      ] = positionID;

      if(!EnableCombinedSymbolWindowRisk || !EnableMaxStopLossAmount ||
         MaxStopLossAmount <= 0.0)
      {
         losses++;
         continue;
      }

      datetime entryWindow = GuardianOriginalEntryWindowStart(originalEntryTime);
      int group = -1;
      for(int j = 0; j < ArraySize(groupCounts); j++)
      {
         if(groupSymbols[j] == dealSymbol &&
            groupWindows[j] == entryWindow &&
            groupSeconds[j] == stopSecond &&
            (entryWindow != 0 || groupUngroupedIDs[j] == positionID))
         {
            group = j;
            break;
         }
      }

      if(group < 0)
      {
         group = ArraySize(groupCounts);
         ArrayResize(groupSymbols, group + 1);
         ArrayResize(groupWindows, group + 1);
         ArrayResize(groupSeconds, group + 1);
         ArrayResize(groupUngroupedIDs, group + 1);
         ArrayResize(groupCounts, group + 1);
         ArrayResize(groupPlannedLosses, group + 1);
         ArrayResize(groupRisksKnown, group + 1);
         groupSymbols[group] = dealSymbol;
         groupWindows[group] = entryWindow;
         groupSeconds[group] = stopSecond;
         groupUngroupedIDs[group] = positionID;
         groupCounts[group] = 0;
         groupPlannedLosses[group] = 0.0;
         groupRisksKnown[group] = true;
      }

      groupCounts[group]++;
      double estimated = 0.0;
      ENUM_ORDER_TYPE direction = positionType == DEAL_TYPE_BUY ?
         ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!hasEntry || stopPrice <= 0.0 || stopVolume <= 0.0 ||
         !OrderCalcProfit(direction, dealSymbol, stopVolume,
                          entryPrice, stopPrice, estimated))
         groupRisksKnown[group] = false;
      else
         groupPlannedLosses[group] += MathMax(0.0, -estimated);
   }

   for(int i = 0; i < ArraySize(groupCounts); i++)
   {
      if(groupCounts[i] >= 2 && groupWindows[i] != 0 &&
         groupRisksKnown[i] &&
         groupPlannedLosses[i] <= MaxStopLossAmount + 0.001 &&
         GuardianWindowHadConcurrentEntries(groupSymbols[i],
                                            groupWindows[i],
                                            groupSeconds[i]))
      {
         losses++;
         continue;
      }

      if(groupCounts[i] == 1 && groupWindows[i] != 0 &&
         GuardianWindowHadConcurrentEntries(groupSymbols[i],
                                            groupWindows[i],
                                            groupSeconds[i],
                                            groupUngroupedIDs[i]))
         negativeSLs++;
      else
         losses += groupCounts[i];
   }

   return losses;
}

//==================================================
// COUNT NEGATIVE MANUAL CLOSES
//
// Only manual CLIENT / MOBILE / WEB closes.
// Only negative result.
//==================================================

int GuardianCountNegativeManualCloses(
   datetime fromTime,
   datetime untilTime = 0,
   string symbolFilter = ""
)
{
   if(untilTime <= 0)
      untilTime = TimeCurrent();
   ResetLastError();

   if(!HistorySelect(
         fromTime,
         untilTime
      ))
   {
      Print(
         "GUARDIAN: HistorySelect failed | Error=",
         GetLastError()
      );

      return 0;
   }

   int negativeCloses = 0;

   int totalDeals =
      HistoryDealsTotal();

   for(int i = 0; i < totalDeals; i++)
   {
      ulong dealTicket =
         HistoryDealGetTicket(i);

      if(dealTicket == 0)
         continue;

      if(symbolFilter != "" &&
         HistoryDealGetString(dealTicket, DEAL_SYMBOL) != symbolFilter)
         continue;

      long entryType =
         HistoryDealGetInteger(
            dealTicket,
            DEAL_ENTRY
         );

      // Manual close / exit
      if(
         entryType != DEAL_ENTRY_OUT &&
         entryType != DEAL_ENTRY_OUT_BY &&
         entryType != DEAL_ENTRY_INOUT
      )
      {
         continue;
      }

      long reason =
         HistoryDealGetInteger(
            dealTicket,
            DEAL_REASON
         );

      if(!GuardianIsManualDealReason(reason))
         continue;

      double result =
         HistoryDealGetDouble(
            dealTicket,
            DEAL_PROFIT
         )
         +
         HistoryDealGetDouble(
            dealTicket,
            DEAL_SWAP
         )
         +
         HistoryDealGetDouble(
            dealTicket,
            DEAL_COMMISSION
         )
         +
         HistoryDealGetDouble(
            dealTicket,
            DEAL_FEE
         );

      if(result < 0.0)
      {
         negativeCloses++;
      }
   }

   return negativeCloses;
}

//==================================================
// CONVERT NEGATIVE MANUAL CLOSES TO SLs
//
// Every 2 negative closes = 1 SL
//==================================================

int GuardianNegativeClosesToSL(
   int negativeCloses
)
{
   return negativeCloses / 2;
}

//==================================================
// DAILY AND WEEKLY LOSS BREAKDOWNS
//==================================================

void GuardianDailyLossBreakdown(int &actualSLs, int &negativeCloses,
                                int &exemptCount)
{
   int negativeStops = 0;
   actualSLs = GuardianCountSLHits(GuardianTodayStart(), exemptCount,
                                   true, negativeStops);
   negativeCloses =
      GuardianCountNegativeManualCloses(GuardianTodayStart()) +
      negativeStops;
}

void GuardianWeeklyLossBreakdown(int &actualSLs, int &negativeCloses,
                                 int &exemptCount)
{
   int negativeStops = 0;
   actualSLs = GuardianCountSLHits(GuardianWeekStart(), exemptCount,
                                   false, negativeStops);
   negativeCloses =
      GuardianCountNegativeManualCloses(GuardianWeekStart()) +
      negativeStops;
}

#endif

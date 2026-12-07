#ifndef __MANUAL_TRADING_GUARDIAN_NOTES__
#define __MANUAL_TRADING_GUARDIAN_NOTES__

#include "Guardian_Toggles.mqh"

const string GuardianNotesToggleName = "GuardianNotesToggle";
const string GuardianNotesMoveName = "GuardianNotesMove";
const string GuardianNotesReversalsName = "GuardianNotesReversals";
const string GuardianNotesContinuationsName = "GuardianNotesContinuations";
const string GuardianNotesReminderName = "GuardianNotesReminder";
const string GuardianNotesCloseName = "GuardianNotesClose";
const int GuardianNotesLinesPerGroup = 5;
const int GuardianNotesReminderLines = 10;
const int GuardianNotesLineCount = 25;
const int GuardianNotesGroupButtonWidth = 122;
const int GuardianNotesGroupButtonStep = 126;
const int GuardianNotesGroupRowWidth = 500;
string GuardianNotesLines[25];
bool GuardianNotesDirty[25];
bool GuardianNotesVisible = false;
bool GuardianNotesEditing = false;
double GuardianNotesKnownRevision = 0.0;
int GuardianNotesActiveGroup = 0;
int GuardianNotesXDistance = 12;
int GuardianNotesYDistance = 315;

string GuardianNotesPositionKey(string axis)
{
   return "MG.Notes." + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) +
          "." + _Symbol + "." + IntegerToString((int)_Period) + "." + axis;
}

void GuardianNotesClampPosition()
{
   int width = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int height = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   GuardianNotesXDistance = MathMax(0, GuardianNotesXDistance);
   GuardianNotesYDistance = MathMax(35, GuardianNotesYDistance);
   if(width > GuardianNotesGroupRowWidth)
      GuardianNotesXDistance = MathMin(GuardianNotesXDistance,
                                       width - GuardianNotesGroupRowWidth);
   int panelHeight = GuardianNotesActiveGroup == 2 ? 350 : 255;
   if(height > panelHeight + 35)
      GuardianNotesYDistance = MathMin(GuardianNotesYDistance, height - panelHeight);
}

int GuardianNotesFieldWidth()
{
   int chartWidth = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   return MathMax(180, MathMin(560, chartWidth - GuardianNotesXDistance - 12));
}

void GuardianNotesLoadPosition()
{
   double stored = 0.0;
   if(GlobalVariableGet(GuardianNotesPositionKey("X"), stored))
      GuardianNotesXDistance = (int)stored;
   if(GlobalVariableGet(GuardianNotesPositionKey("Y"), stored))
      GuardianNotesYDistance = (int)stored;
   GuardianNotesClampPosition();
}

string GuardianNotesEditName(int index)
{
   return "GuardianNotesEdit" + IntegerToString(index + 1);
}

int GuardianNotesEditYOffset(int index)
{
   int row = index >= 20 ? index - 20 :
             index >= 10 ? index - 10 : index % GuardianNotesLinesPerGroup;
   return 68 + 28 * row;
}

string GuardianNotesFileName()
{
   return "ManualGuardian_Notes_" +
          IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + ".txt";
}

string GuardianNotesRevisionKey()
{
   return "MG.Notes.Revision." +
          IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN));
}

bool GuardianNotesReadFile(string fileName, string &lines[])
{
   for(int i = 0; i < GuardianNotesLineCount; i++)
      lines[i] = "";

   int handle = FileOpen(fileName, FILE_READ | FILE_TXT | FILE_UNICODE |
                         FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(handle == INVALID_HANDLE)
      return false;

   string storedLines[25];
   int storedCount = 0;
   while(storedCount < 25 && !FileIsEnding(handle))
      storedLines[storedCount++] = FileReadString(handle);

   FileClose(handle);

   // Earlier builds saved three lines per group. Keep both groups intact.
   if(storedCount <= 6)
   {
      for(int i = 0; i < MathMin(3, storedCount); i++)
         lines[i] = storedLines[i];
      for(int i = 3; i < storedCount; i++)
         lines[GuardianNotesLinesPerGroup + i - 3] = storedLines[i];
   }
   else
   {
      for(int i = 0; i < storedCount; i++)
         lines[i] = storedLines[i];
   }
   return true;
}

void GuardianNotesLoad()
{
   string loaded[];
   ArrayResize(loaded, GuardianNotesLineCount);
   GuardianNotesReadFile(GuardianNotesFileName(), loaded);

   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      GuardianNotesLines[i] = loaded[i];
      GuardianNotesDirty[i] = false;
   }

   GlobalVariableGet(GuardianNotesRevisionKey(), GuardianNotesKnownRevision);
}

void GuardianNotesCaptureEdits()
{
   if(!GuardianNotesVisible)
      return;

   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      string name = GuardianNotesEditName(i);
      if(ObjectFind(0, name) >= 0)
      {
         string entered = ObjectGetString(0, name, OBJPROP_TEXT);
         if(entered != GuardianNotesLines[i])
         {
            GuardianNotesLines[i] = entered;
            GuardianNotesDirty[i] = true;
         }
      }
   }
}

void GuardianNotesSave()
{
   bool hasChanges = false;
   for(int i = 0; i < GuardianNotesLineCount; i++)
      hasChanges = hasChanges || GuardianNotesDirty[i];
   if(!hasChanges)
      return;

   string latest[];
   ArrayResize(latest, GuardianNotesLineCount);
   if(!GuardianNotesReadFile(GuardianNotesFileName(), latest))
   {
      for(int i = 0; i < GuardianNotesLineCount; i++)
         latest[i] = GuardianNotesLines[i];
   }
   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      if(GuardianNotesDirty[i])
         latest[i] = GuardianNotesLines[i];
   }

   int handle = FileOpen(GuardianNotesFileName(), FILE_WRITE | FILE_TXT | FILE_UNICODE |
                         FILE_SHARE_READ | FILE_SHARE_WRITE);
   if(handle == INVALID_HANDLE)
   {
      Print("GUARDIAN: FAILED TO SAVE NOTES | Error=", GetLastError());
      return;
   }

   for(int i = 0; i < GuardianNotesLineCount; i++)
      FileWriteString(handle, latest[i] + "\r\n");

   FileClose(handle);
   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      GuardianNotesLines[i] = latest[i];
      GuardianNotesDirty[i] = false;
   }

   double revision = 0.0;
   GlobalVariableGet(GuardianNotesRevisionKey(), revision);
   GuardianNotesKnownRevision = revision + 1.0;
   GlobalVariableSet(GuardianNotesRevisionKey(), GuardianNotesKnownRevision);

   if(GuardianNotesVisible && !GuardianNotesEditing)
   {
      for(int i = 0; i < GuardianNotesLineCount; i++)
      {
         string name = GuardianNotesEditName(i);
         if(ObjectFind(0, name) >= 0)
            ObjectSetString(0, name, OBJPROP_TEXT, GuardianNotesLines[i]);
      }
   }
}

void GuardianNotesRefresh()
{
   if(!ShowNotesPanel)
      return;

   string latest[];
   ArrayResize(latest, GuardianNotesLineCount);
   if(!GuardianNotesReadFile(GuardianNotesFileName(), latest))
      return;

   bool changed = false;
   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      if(GuardianNotesDirty[i] || GuardianNotesLines[i] == latest[i])
         continue;
      string name = GuardianNotesEditName(i);
      if(GuardianNotesVisible && ObjectFind(0, name) >= 0 &&
         ObjectGetString(0, name, OBJPROP_TEXT) != GuardianNotesLines[i])
         continue; // Keep text being typed locally until its edit finishes.
      changed = true;
      GuardianNotesLines[i] = latest[i];
      if(GuardianNotesVisible)
      {
         if(ObjectFind(0, name) >= 0)
            ObjectSetString(0, name, OBJPROP_TEXT, latest[i]);
      }
   }
   if(changed)
      ChartRedraw(0);
}

void GuardianNotesSetToggle()
{
   if(ObjectFind(0, GuardianNotesToggleName) < 0)
      ObjectCreate(0, GuardianNotesToggleName, OBJ_BUTTON, 0, 0, 0);

   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_XDISTANCE, GuardianNotesXDistance);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_YDISTANCE, GuardianNotesYDistance);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_XSIZE, 140);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_YSIZE, 30);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_BGCOLOR, clrDodgerBlue);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_FONTSIZE, 10);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, GuardianNotesToggleName, OBJPROP_STATE, false);
   ObjectSetString(0, GuardianNotesToggleName, OBJPROP_TEXT,
                   GuardianNotesVisible ? "HIDE PANEL" : "SHOW PANEL");
}

void GuardianNotesSetMoveHandle()
{
   if(ObjectFind(0, GuardianNotesMoveName) < 0)
      ObjectCreate(0, GuardianNotesMoveName, OBJ_BUTTON, 0, 0, 0);

   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_XDISTANCE, GuardianNotesXDistance + 144);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_YDISTANCE, GuardianNotesYDistance);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_XSIZE, 72);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_YSIZE, 30);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_SELECTED, true);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_STATE, false);
   ObjectSetString(0, GuardianNotesMoveName, OBJPROP_TEXT, "MOVE");
}

void GuardianNotesSetGroupButton(string name, string label, int group)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_LOWER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,
                    GuardianNotesXDistance + GuardianNotesGroupButtonStep * group);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, GuardianNotesYDistance + 36);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, GuardianNotesGroupButtonWidth);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 26);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,
                    group == GuardianNotesActiveGroup ? clrDarkGreen : clrDarkSlateGray);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
   ObjectSetString(0, name, OBJPROP_TEXT, label);
}

void GuardianNotesSetGroupButtons()
{
   GuardianNotesSetGroupButton(GuardianNotesReversalsName, "REVERSAL", 0);
   GuardianNotesSetGroupButton(GuardianNotesContinuationsName, "CONTINUATION", 1);
   GuardianNotesSetGroupButton(GuardianNotesReminderName, "REMINDER", 2);
   GuardianNotesSetGroupButton(GuardianNotesCloseName, "CLOSE", 3);
}

void GuardianNotesShowEdits()
{
   GuardianNotesSetGroupButtons();
   int fieldCount = GuardianNotesActiveGroup == 2 ?
                    GuardianNotesReminderLines : GuardianNotesLinesPerGroup;
   for(int i = 0; i < fieldCount; i++)
   {
      int lineIndex = GuardianNotesActiveGroup == 3 ? 20 + i :
                      GuardianNotesActiveGroup * GuardianNotesLinesPerGroup + i;
      string name = GuardianNotesEditName(lineIndex);
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);

      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, GuardianNotesXDistance);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE,
                       GuardianNotesYDistance + GuardianNotesEditYOffset(lineIndex));
      ObjectSetInteger(0, name, OBJPROP_XSIZE, GuardianNotesFieldWidth());
      ObjectSetInteger(0, name, OBJPROP_YSIZE, 24);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrBlack);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrWhite);
      ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrGray);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, name, OBJPROP_READONLY, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetString(0, name, OBJPROP_TEXT, GuardianNotesLines[lineIndex]);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, "Edit this line, then press Enter to save");
   }
}

void GuardianNotesHideEdits()
{
   for(int i = 0; i < GuardianNotesLineCount; i++)
      ObjectDelete(0, GuardianNotesEditName(i));
   ObjectDelete(0, GuardianNotesReversalsName);
   ObjectDelete(0, GuardianNotesContinuationsName);
   ObjectDelete(0, GuardianNotesReminderName);
   ObjectDelete(0, GuardianNotesCloseName);
   ObjectDelete(0, "GuardianNotesReminderLabel");
   ObjectDelete(0, "GuardianNotesNotes"); // Old tab objects.
   ObjectDelete(0, "GuardianNotesReminders");
}

void GuardianNotesInit()
{
   GuardianNotesVisible = false;
   GuardianNotesActiveGroup = 0;
   GuardianNotesHideEdits();
   if(!ShowNotesPanel)
   {
      ObjectDelete(0, GuardianNotesToggleName);
      ObjectDelete(0, GuardianNotesMoveName);
      return;
   }

   GuardianNotesLoad();
   GuardianNotesLoadPosition();
   GuardianNotesSetToggle();
   GuardianNotesSetMoveHandle();
}

bool GuardianNotesHandleClick(string objectName)
{
   if(!ShowNotesPanel)
      return false;

   if(objectName == GuardianNotesMoveName)
   {
      ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_STATE, false);
      ObjectSetInteger(0, GuardianNotesMoveName, OBJPROP_SELECTED, true);
      return true;
   }

   if(objectName == GuardianNotesReversalsName ||
      objectName == GuardianNotesContinuationsName ||
      objectName == GuardianNotesReminderName ||
      objectName == GuardianNotesCloseName)
   {
      int nextGroup = objectName == GuardianNotesReversalsName ? 0 :
                      objectName == GuardianNotesContinuationsName ? 1 :
                      objectName == GuardianNotesReminderName ? 2 : 3;
      if(nextGroup != GuardianNotesActiveGroup)
      {
         GuardianNotesCaptureEdits();
         GuardianNotesEditing = false;
         GuardianNotesSave();
         GuardianNotesHideEdits();
         GuardianNotesActiveGroup = nextGroup;
         GuardianNotesClampPosition();
         GuardianNotesSetToggle();
         GuardianNotesSetMoveHandle();
         GuardianNotesShowEdits();
         ChartRedraw(0);
      }
      return true;
   }

   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      if(objectName == GuardianNotesEditName(i))
      {
         GuardianNotesEditing = true;
         return true;
      }
   }

   if(objectName != GuardianNotesToggleName)
      return false;

   if(GuardianNotesVisible)
   {
      GuardianNotesCaptureEdits();
      GuardianNotesEditing = false;
      GuardianNotesSave();
      GuardianNotesVisible = false;
      GuardianNotesHideEdits();
   }
   else
   {
      GuardianNotesVisible = true;
      GuardianNotesShowEdits();
   }

   GuardianNotesSetToggle();
   ChartRedraw(0);
   return true;
}

bool GuardianNotesHandleDrag(string objectName)
{
   if(!ShowNotesPanel)
      return false;

   if(objectName != GuardianNotesMoveName)
      return false;

   GuardianNotesXDistance = (int)ObjectGetInteger(0, GuardianNotesMoveName,
                                                  OBJPROP_XDISTANCE) - 144;
   GuardianNotesYDistance = (int)ObjectGetInteger(0, GuardianNotesMoveName,
                                                  OBJPROP_YDISTANCE);
   GuardianNotesClampPosition();
   GlobalVariableSet(GuardianNotesPositionKey("X"), (double)GuardianNotesXDistance);
   GlobalVariableSet(GuardianNotesPositionKey("Y"), (double)GuardianNotesYDistance);
   GuardianNotesSetToggle();
   GuardianNotesSetMoveHandle();
   if(GuardianNotesVisible)
   {
      GuardianNotesSetGroupButtons();
      for(int i = 0; i < GuardianNotesLineCount; i++)
      {
         string name = GuardianNotesEditName(i);
         if(ObjectFind(0, name) < 0)
            continue;
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, GuardianNotesXDistance);
         ObjectSetInteger(0, name, OBJPROP_XSIZE, GuardianNotesFieldWidth());
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE,
                          GuardianNotesYDistance + GuardianNotesEditYOffset(i));
      }
   }
   ChartRedraw(0);
   return true;
}

void GuardianNotesHandleChartChange()
{
   if(!ShowNotesPanel)
      return;

   GuardianNotesClampPosition();
   GuardianNotesSetToggle();
   GuardianNotesSetMoveHandle();
   if(GuardianNotesVisible)
   {
      GuardianNotesSetGroupButtons();
      for(int i = 0; i < GuardianNotesLineCount; i++)
      {
         string name = GuardianNotesEditName(i);
         if(ObjectFind(0, name) < 0)
            continue;
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, GuardianNotesXDistance);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE,
                          GuardianNotesYDistance + GuardianNotesEditYOffset(i));
         ObjectSetInteger(0, name, OBJPROP_XSIZE, GuardianNotesFieldWidth());
      }
   }
}

void GuardianNotesHandleEndEdit(string objectName)
{
   if(!ShowNotesPanel)
      return;

   for(int i = 0; i < GuardianNotesLineCount; i++)
   {
      if(objectName == GuardianNotesEditName(i))
      {
         GuardianNotesCaptureEdits();
         GuardianNotesEditing = false;
         GuardianNotesSave();
         GuardianNotesRefresh();
         return;
      }
   }
}

void GuardianNotesDeinit()
{
   if(ShowNotesPanel)
   {
      GuardianNotesCaptureEdits();
      GuardianNotesEditing = false;
      GuardianNotesSave();
   }
   GuardianNotesHideEdits();
   ObjectDelete(0, GuardianNotesToggleName);
   ObjectDelete(0, GuardianNotesMoveName);
}

#endif

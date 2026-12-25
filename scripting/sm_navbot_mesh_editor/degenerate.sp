/**
 * Degenerate Areas menu: lists areas NavBot logged as degenerate since the mesh last loaded, and deletes them.
 */

#define DEGEN_TAG "[NavBot] Degenerate Navigation Area #"
#define DEGEN_LOAD_MARGIN 10

enum struct DegenEntry
{
	int id;
	char pos[64];
}

ArrayList g_DegenList = null;
ArrayList g_DegenDeleted = null; // IDs deleted since the mesh loaded; still in the log
int g_MeshLoadStamp = 0;
int g_PendingDegenId = -1;

// Called from OnNavBotNavMeshLoaded; errors are logged during the load, just before this.
void Degen_OnMeshLoaded()
{
	g_MeshLoadStamp = GetTime();
	if (g_DegenDeleted != null) { g_DegenDeleted.Clear(); }
}

// Log timestamps are local time, so compare as local "YYYYMMDDHHMMSS" strings.
void GetDegenThresholdKey(char[] buffer, int maxlen)
{
	int stamp = g_MeshLoadStamp;
	if (stamp == 0) { stamp = GetTime() - RoundToFloor(GetGameTime()); }

	FormatTime(buffer, maxlen, "%Y%m%d%H%M%S", stamp - DEGEN_LOAD_MARGIN);
}

// "L 12/02/2026 - 02:47:15: ..." -> "20261202024715". False if the line is not a timestamped log line.
bool GetLogLineKey(const char[] line, char[] key, int maxlen)
{
	if (strlen(line) < 24 || line[0] != 'L' || line[4] != '/' || line[7] != '/' || line[17] != ':' || line[23] != ':') { return false; }

	Format(key, maxlen, "%c%c%c%c%c%c%c%c%c%c%c%c%c%c",
		line[8], line[9], line[10], line[11], line[2], line[3], line[5], line[6],
		line[15], line[16], line[18], line[19], line[21], line[22]);
	return true;
}

void ScanDegenLogFile(const char[] path, const char[] thresholdKey)
{
	File file = OpenFile(path, "r");
	if (file == null) { return; }

	char line[512], key[16];

	while (file.ReadLine(line, sizeof(line)))
	{
		int tag = StrContains(line, DEGEN_TAG);
		if (tag == -1) { continue; }
		if (!GetLogLineKey(line, key, sizeof(key)) || strcmp(key, thresholdKey) < 0) { continue; }

		DegenEntry entry;
		entry.id = StringToInt(line[tag + strlen(DEGEN_TAG)]);
		if (entry.id <= 0 || g_DegenDeleted.FindValue(entry.id) != -1) { continue; }

		int setpos = StrContains(line[tag], "setpos ");
		if (setpos != -1) { strcopy(entry.pos, sizeof(entry.pos), line[tag + setpos + 7]); }
		TrimString(entry.pos);

		bool exists = false;
		for (int i = 0; i < g_DegenList.Length; i++)
		{
			if (g_DegenList.Get(i, DegenEntry::id) == entry.id) { exists = true; break; }
		}

		if (!exists) { g_DegenList.PushArray(entry); }
	}

	delete file;
}

// Reads yesterday's and today's SourceMod error logs; the mesh may have loaded before midnight.
void ScanDegenLogs()
{
	if (g_DegenList == null) { g_DegenList = new ArrayList(sizeof(DegenEntry)); }
	if (g_DegenDeleted == null) { g_DegenDeleted = new ArrayList(); }
	g_DegenList.Clear();

	char thresholdKey[16];
	GetDegenThresholdKey(thresholdKey, sizeof(thresholdKey));

	int now = GetTime();
	char date[16], path[PLATFORM_MAX_PATH];

	FormatTime(date, sizeof(date), "%Y%m%d", now - 86400);
	BuildPath(Path_SM, path, sizeof(path), "logs/errors_%s.log", date);
	ScanDegenLogFile(path, thresholdKey);

	FormatTime(date, sizeof(date), "%Y%m%d", now);
	BuildPath(Path_SM, path, sizeof(path), "logs/errors_%s.log", date);
	ScanDegenLogFile(path, thresholdKey);
}

void ShowDegenMenu(int client, bool rescan = true)
{
	g_ClientSection[client] = SECTION_DEGEN;
	if (rescan || g_DegenList == null) { ScanDegenLogs(); }

	if (g_hCvarNavEdit == null) { g_hCvarNavEdit = FindConVar("sm_nav_edit"); }
	bool editingEnabled = (g_hCvarNavEdit != null && g_hCvarNavEdit.BoolValue);

	char map[PLATFORM_MAX_PATH];
	GetCurrentMap(map, sizeof(map));

	Menu menu = new Menu(MenuHandler_Degen);
	menu.SetTitle("Degenerate Areas: %s (%d)%s", map, g_DegenList.Length, editingEnabled ? "" : " [NAV EDIT OFF]");
	menu.AddItem("rescan", "Rescan Error Log");

	if (g_DegenList.Length == 0)
	{
		menu.AddItem("", "None logged since the mesh loaded", ITEMDRAW_DISABLED);
	}

	DegenEntry entry;
	char info[16], label[96];

	for (int i = 0; i < g_DegenList.Length; i++)
	{
		g_DegenList.GetArray(i, entry);
		IntToString(entry.id, info, sizeof(info));
		Format(label, sizeof(label), "#%d at %s", entry.id, entry.pos);
		menu.AddItem(info, label, editingEnabled ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	}

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Degen(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "rescan"))
		{
			ShowDegenMenu(client);
		}
		else
		{
			ShowDegenDeleteConfirm(client, StringToInt(info));
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowTopMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowDegenDeleteConfirm(int client, int areaId)
{
	g_PendingDegenId = areaId;

	Menu menu = new Menu(MenuHandler_DegenDeleteConfirm);
	menu.SetTitle("Delete nav area #%d?", areaId);
	menu.AddItem("yes", "Yes, delete it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DegenDeleteConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes") && g_PendingDegenId > 0)
		{
			// delete_marked falls back to the selected set when it holds exactly one area and nothing is marked
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_clear_selected_set");
			ServerCommand("sm_nav_add_to_selected_set_by_id %d", g_PendingDegenId);
			ServerCommand("sm_nav_delete_marked");
			g_bMarked = false;
			g_DegenDeleted.Push(g_PendingDegenId);

			for (int i = 0; i < g_DegenList.Length; i++)
			{
				if (g_DegenList.Get(i, DegenEntry::id) == g_PendingDegenId) { g_DegenList.Erase(i); break; }
			}

			PrintToChat(client, "[NavBot Mesh Editor] Deleted area #%d. Save the mesh to keep the change.", g_PendingDegenId);
		}

		g_PendingDegenId = -1;
		ShowDegenMenu(client, false);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

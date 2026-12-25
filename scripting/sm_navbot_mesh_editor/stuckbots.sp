/**
 * Stuck Bot Events: sprite markers and teleports for stuck bot locations read from
 * stucklog_<map>_<YYYYMMDD>.log files in the SourceMod logs folder (newest file per map).
 */

#define MAX_STUCK_BOTS 256
#define STUCK_TELEPORT_COOLDOWN 0.5
#define STUCK_SPRITE_HEIGHT 16.0

float g_StuckPos[MAX_STUCK_BOTS][3];
int g_StuckCount = 0;

int g_StuckSprites[MAX_STUCK_BOTS];
bool g_StuckSpritesVisible = false;

// Maps that have at least one stucklog file.
ArrayList g_StuckMaps = null;

char g_StuckCurrentMap[64];
char g_StuckSelectedMap[64];
char g_StuckLogFile[PLATFORM_MAX_PATH];

int g_StuckIndex[MAXPLAYERS + 1];
float g_StuckLastTeleport[MAXPLAYERS + 1];

char g_StuckSpriteModel[64];
char g_StuckRenderMode[4];
char g_StuckRenderAmt[4];
char g_StuckGlowProxySize[8];
char g_StuckScale[8];

void Stuck_OnPluginStart()
{
	g_StuckMaps = new ArrayList(ByteCountToCells(64));

	char gameFolder[32];
	GetGameFolderName(gameFolder, sizeof(gameFolder));

	if (StrEqual(gameFolder, "zps", false))
	{
		strcopy(g_StuckSpriteModel, sizeof(g_StuckSpriteModel), "sprites/glow03.spr");
		strcopy(g_StuckRenderMode, sizeof(g_StuckRenderMode), "9");
		strcopy(g_StuckRenderAmt, sizeof(g_StuckRenderAmt), "255");
		strcopy(g_StuckGlowProxySize, sizeof(g_StuckGlowProxySize), "1");
		strcopy(g_StuckScale, sizeof(g_StuckScale), "4");
	}
	else
	{
		// DoD:S settings; used for any other game too.
		strcopy(g_StuckSpriteModel, sizeof(g_StuckSpriteModel), "sprites/glow01.vmt");
		strcopy(g_StuckRenderMode, sizeof(g_StuckRenderMode), "5");
		g_StuckRenderAmt[0] = '\0';
		g_StuckGlowProxySize[0] = '\0';
		strcopy(g_StuckScale, sizeof(g_StuckScale), "0.5");
	}
}

void Stuck_OnMapStart()
{
	g_StuckCount = 0;
	g_StuckSpritesVisible = false;
	g_StuckLogFile[0] = '\0';
	g_StuckMaps.Clear();

	// GetGameTime() restarts near zero on each map, so stale cooldowns would block teleports.
	for (int i = 1; i <= MaxClients; i++)
	{
		g_StuckIndex[i] = 0;
		g_StuckLastTeleport[i] = 0.0;
	}

	GetCurrentMap(g_StuckCurrentMap, sizeof(g_StuckCurrentMap));
	PrecacheModel(g_StuckSpriteModel, true);

	ScanStuckLogs();
}

void Stuck_OnMapEnd()
{
	KillStuckSprites();
	g_StuckSpritesVisible = false;
}

int GetStuckMapCount()
{
	return g_StuckMaps == null ? 0 : g_StuckMaps.Length;
}

// "stucklog_<map>_<YYYYMMDD>.log" -> map, date. False if the name does not match.
bool ExtractStuckMapAndDate(const char[] filename, char[] mapOut, int mapSize, char[] dateOut, int dateSize)
{
	if (strncmp(filename, "stucklog_", 9) != 0) { return false; }

	int fnLen = strlen(filename);
	if (fnLen < 14 || !StrEqual(filename[fnLen - 4], ".log")) { return false; }

	char work[256];
	strcopy(work, sizeof(work), filename[9]);
	int workLen = strlen(work) - 4;
	work[workLen] = '\0';

	if (workLen < 10 || work[workLen - 9] != '_') { return false; }

	for (int i = workLen - 8; i < workLen; i++)
	{
		if (work[i] < '0' || work[i] > '9') { return false; }
	}

	strcopy(dateOut, dateSize, work[workLen - 8]);
	work[workLen - 9] = '\0';
	strcopy(mapOut, mapSize, work);
	return true;
}

// One point per nav area ID; lines without an area ID are always kept.
void ParseStuckLog(const char[] filepath)
{
	File f = OpenFile(filepath, "r");
	if (f == null) { return; }

	ArrayList seenAreaIds = new ArrayList();
	char line[512];

	while (f.ReadLine(line, sizeof(line)))
	{
		int atPos = StrContains(line, " at <");
		if (atPos == -1) { continue; }

		int startPos = atPos + 5;
		int endOffset = StrContains(line[startPos], ">");
		if (endOffset == -1) { continue; }

		char coords[64];
		strcopy(coords, sizeof(coords), line[startPos]);
		coords[endOffset] = '\0';

		char parts[3][32];
		if (ExplodeString(coords, " ", parts, 3, 32) < 3) { continue; }

		int areaId = -1;
		int areaPos = StrContains(line, " Last Known Nav Area ID <");

		if (areaPos != -1)
		{
			int areaStart = areaPos + 25;
			int areaEndOffset = StrContains(line[areaStart], ">");

			if (areaEndOffset != -1)
			{
				char areaStr[16];
				strcopy(areaStr, sizeof(areaStr), line[areaStart]);
				areaStr[areaEndOffset] = '\0';
				areaId = StringToInt(areaStr);
			}
		}

		if (areaId != -1)
		{
			if (seenAreaIds.FindValue(areaId) != -1) { continue; }
			seenAreaIds.Push(areaId);
		}

		if (g_StuckCount >= MAX_STUCK_BOTS) { break; }

		g_StuckPos[g_StuckCount][0] = StringToFloat(parts[0]);
		g_StuckPos[g_StuckCount][1] = StringToFloat(parts[1]);
		g_StuckPos[g_StuckCount][2] = StringToFloat(parts[2]);
		g_StuckCount++;
	}

	delete seenAreaIds;
	delete f;
}

// Builds the map list and loads the newest stucklog for the current map.
void ScanStuckLogs()
{
	char logsDir[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, logsDir, sizeof(logsDir), "logs");

	DirectoryListing dir = OpenDirectory(logsDir);
	if (dir == null) { return; }

	char bestDate[16];
	bestDate[0] = '\0';

	char filename[256], mapName[64], dateStr[16];
	FileType ft;

	while (dir.GetNext(filename, sizeof(filename), ft))
	{
		if (ft != FileType_File) { continue; }
		if (!ExtractStuckMapAndDate(filename, mapName, sizeof(mapName), dateStr, sizeof(dateStr))) { continue; }

		if (g_StuckMaps.FindString(mapName) == -1) { g_StuckMaps.PushString(mapName); }

		if (StrEqual(mapName, g_StuckCurrentMap, false) && strcmp(dateStr, bestDate) > 0)
		{
			strcopy(bestDate, sizeof(bestDate), dateStr);
			Format(g_StuckLogFile, sizeof(g_StuckLogFile), "%s/%s", logsDir, filename);
		}
	}

	delete dir;

	if (g_StuckLogFile[0] != '\0') { ParseStuckLog(g_StuckLogFile); }
}

bool FindNewestStuckLog(const char[] mapName, char[] fileOut, int fileOutSize)
{
	char logsDir[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, logsDir, sizeof(logsDir), "logs");

	DirectoryListing dir = OpenDirectory(logsDir);
	if (dir == null) { return false; }

	char bestDate[16];
	bestDate[0] = '\0';
	fileOut[0] = '\0';

	char filename[256], foundMap[64], dateStr[16];
	FileType ft;

	while (dir.GetNext(filename, sizeof(filename), ft))
	{
		if (ft != FileType_File) { continue; }
		if (!ExtractStuckMapAndDate(filename, foundMap, sizeof(foundMap), dateStr, sizeof(dateStr))) { continue; }
		if (!StrEqual(foundMap, mapName, false)) { continue; }

		if (strcmp(dateStr, bestDate) > 0)
		{
			strcopy(bestDate, sizeof(bestDate), dateStr);
			Format(fileOut, fileOutSize, "%s/%s", logsDir, filename);
		}
	}

	delete dir;
	return fileOut[0] != '\0';
}

// ─── Map list ────────────────────────────────────────────────────────────────

void ShowStuckMapListMenu(int client)
{
	Menu menu = new Menu(MenuHandler_StuckMapList);
	menu.SetTitle("Stuck Bot Events (%d maps)", GetStuckMapCount());

	char mapName[64], mapDisplay[64], entry[128];

	for (int i = 0; i < g_StuckMaps.Length; i++)
	{
		g_StuckMaps.GetString(i, mapName, sizeof(mapName));
		GetMapDisplayName(mapName, mapDisplay, sizeof(mapDisplay));

		if (StrEqual(mapName, g_StuckCurrentMap, false))
		{
			Format(entry, sizeof(entry), "[current] %s - %d pts", mapDisplay, g_StuckCount);
		}
		else
		{
			strcopy(entry, sizeof(entry), mapDisplay);
		}

		menu.AddItem(mapName, entry);
	}

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_StuckMapList(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char mapName[64];
		menu.GetItem(position, mapName, sizeof(mapName));

		if (StrEqual(mapName, g_StuckCurrentMap, false))
		{
			ShowStuckToggleMenu(client);
		}
		else
		{
			strcopy(g_StuckSelectedMap, sizeof(g_StuckSelectedMap), mapName);
			ShowStuckChangeLevelMenu(client);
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

// ─── Current map ─────────────────────────────────────────────────────────────

void ShowStuckToggleMenuDeferred(int client)
{
	CreateTimer(0.1, Timer_ShowStuckToggleMenu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ShowStuckToggleMenu(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client != 0 && IsClientInGame(client)) { ShowStuckToggleMenu(client); }
	return Plugin_Stop;
}

void ShowStuckToggleMenu(int client)
{
	char displayMap[64];
	GetMapDisplayName(g_StuckCurrentMap, displayMap, sizeof(displayMap));

	Menu menu = new Menu(MenuHandler_StuckToggle);

	if (g_StuckSpritesVisible && g_StuckCount > 0)
	{
		menu.SetTitle("Stuck Bot Events: %s\nLocation %d of %d", displayMap, g_StuckIndex[client] + 1, g_StuckCount);
	}
	else
	{
		menu.SetTitle("Stuck Bot Events: %s", displayMap);
	}

	char toggleLabel[64];
	Format(toggleLabel, sizeof(toggleLabel), "%s Sprites (%d locations)", g_StuckSpritesVisible ? "Hide" : "Show", g_StuckCount);

	int navDraw = (g_StuckSpritesVisible && g_StuckCount > 0) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED;

	menu.AddItem("toggle", toggleLabel);
	menu.AddItem("prev", "Previous", navDraw);
	menu.AddItem("next", "Next", navDraw);
	menu.AddItem("delete", "Delete Log File", g_StuckLogFile[0] != '\0' ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_StuckToggle(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "toggle"))
		{
			if (g_StuckSpritesVisible) { KillStuckSprites(); }
			else { SpawnStuckSprites(); }

			g_StuckSpritesVisible = !g_StuckSpritesVisible;
			ShowStuckToggleMenuDeferred(client);
		}
		else if (StrEqual(info, "prev") || StrEqual(info, "next"))
		{
			StepStuckLocation(client, StrEqual(info, "next"));
			ShowStuckToggleMenuDeferred(client);
		}
		else if (StrEqual(info, "delete"))
		{
			ShowStuckDeleteConfirm(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowStuckMapListMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void StepStuckLocation(int client, bool next)
{
	if (g_StuckCount == 0) { return; }

	float now = GetGameTime();
	if (now - g_StuckLastTeleport[client] < STUCK_TELEPORT_COOLDOWN) { return; }
	g_StuckLastTeleport[client] = now;

	if (next)
	{
		g_StuckIndex[client]++;
		if (g_StuckIndex[client] >= g_StuckCount) { g_StuckIndex[client] = 0; }
	}
	else
	{
		g_StuckIndex[client]--;
		if (g_StuckIndex[client] < 0) { g_StuckIndex[client] = g_StuckCount - 1; }
	}

	TeleportEntity(client, g_StuckPos[g_StuckIndex[client]], NULL_VECTOR, NULL_VECTOR);
}

// ─── Changelevel ─────────────────────────────────────────────────────────────

void ShowStuckChangeLevelMenu(int client)
{
	char displayMap[64];
	GetMapDisplayName(g_StuckSelectedMap, displayMap, sizeof(displayMap));

	Menu menu = new Menu(MenuHandler_StuckChangeLevel);
	menu.SetTitle("Change level to %s?", displayMap);
	menu.AddItem("yes", "Yes, change level");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_StuckChangeLevel(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes")) { ServerCommand("changelevel %s", g_StuckSelectedMap); }
		else { ShowStuckMapListMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// ─── Delete log file ─────────────────────────────────────────────────────────

void ShowStuckDeleteConfirm(int client)
{
	int slashPos = -1;

	for (int i = strlen(g_StuckLogFile) - 1; i >= 0; i--)
	{
		if (g_StuckLogFile[i] == '/' || g_StuckLogFile[i] == '\\') { slashPos = i; break; }
	}

	Menu menu = new Menu(MenuHandler_StuckDeleteConfirm);
	menu.SetTitle("Delete log file %s?", g_StuckLogFile[slashPos + 1]);
	menu.AddItem("yes", "Yes, delete it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_StuckDeleteConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (!StrEqual(info, "yes"))
		{
			ShowStuckToggleMenu(client);
			return 0;
		}

		DeleteFile(g_StuckLogFile);

		KillStuckSprites();
		g_StuckSpritesVisible = false;
		g_StuckCount = 0;
		g_StuckLogFile[0] = '\0';

		for (int i = 1; i <= MaxClients; i++) { g_StuckIndex[i] = 0; }

		if (FindNewestStuckLog(g_StuckCurrentMap, g_StuckLogFile, sizeof(g_StuckLogFile)))
		{
			ParseStuckLog(g_StuckLogFile);
			ShowStuckToggleMenu(client);
			return 0;
		}

		int mapIdx = g_StuckMaps.FindString(g_StuckCurrentMap);
		if (mapIdx != -1) { g_StuckMaps.Erase(mapIdx); }

		if (g_StuckMaps.Length > 0) { ShowStuckMapListMenu(client); }
		else { ShowTopMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// ─── Sprites ─────────────────────────────────────────────────────────────────

void SpawnStuckSprites()
{
	float pos[3];

	for (int i = 0; i < g_StuckCount; i++)
	{
		g_StuckSprites[i] = CreateEntityByName("env_sprite");
		if (g_StuckSprites[i] == -1) { continue; }

		pos = g_StuckPos[i];
		pos[2] += STUCK_SPRITE_HEIGHT;

		DispatchKeyValue(g_StuckSprites[i], "model", g_StuckSpriteModel);
		DispatchKeyValue(g_StuckSprites[i], "rendermode", g_StuckRenderMode);
		DispatchKeyValue(g_StuckSprites[i], "renderfx", "0");
		DispatchKeyValue(g_StuckSprites[i], "rendercolor", "255 0 0");

		if (g_StuckRenderAmt[0] != '\0') { DispatchKeyValue(g_StuckSprites[i], "renderamt", g_StuckRenderAmt); }
		if (g_StuckGlowProxySize[0] != '\0') { DispatchKeyValue(g_StuckSprites[i], "GlowProxySize", g_StuckGlowProxySize); }

		DispatchKeyValue(g_StuckSprites[i], "scale", g_StuckScale);
		DispatchKeyValue(g_StuckSprites[i], "spawnflags", "1");

		TeleportEntity(g_StuckSprites[i], pos, NULL_VECTOR, NULL_VECTOR);
		DispatchSpawn(g_StuckSprites[i]);
		ActivateEntity(g_StuckSprites[i]);
		AcceptEntityInput(g_StuckSprites[i], "ShowSprite");
	}
}

void KillStuckSprites()
{
	for (int i = 0; i < g_StuckCount; i++)
	{
		if (g_StuckSprites[i] > 0 && IsValidEntity(g_StuckSprites[i])) { AcceptEntityInput(g_StuckSprites[i], "Kill"); }
		g_StuckSprites[i] = -1;
	}
}

/**
 * Places: browse place name databases (Default/Mod/Map/All), select one, then Apply it
 * via sm_nav_use_place. No native API exists for any of this -- console commands only.
 */

enum struct PlaceEntry
{
	char key[64];
	char name[128];
}

#define PLACE_SOURCE_DEFAULT 0
#define PLACE_SOURCE_MOD 1
#define PLACE_SOURCE_MAP 2
#define PLACE_SOURCE_ALL 3

char g_CurrentPlaceKey[64];
char g_CurrentPlaceName[128];
bool g_PlaceModeOn = false;
bool g_PlacePaintingOn = false;

void GetDefaultPlacesPath(char[] path, int maxlen)
{
	BuildPath(Path_SM, path, maxlen, "data/navbot/nav_places.cfg");
}

void GetModPlacesPath(char[] path, int maxlen)
{
	char folder[32];
	GetGameFolderName(folder, sizeof(folder));
	BuildPath(Path_SM, path, maxlen, "data/navbot/%s/nav_places.cfg", folder);
}

void GetMapPlacesPath(char[] path, int maxlen)
{
	char folder[32], map[64];
	GetGameFolderName(folder, sizeof(folder));
	GetCurrentMap(map, sizeof(map));
	BuildPath(Path_SM, path, maxlen, "data/navbot/%s/%s_places.cfg", folder, map);
}

// Parse state -- SMCParser callbacks can't capture locals, so this is set up before each
// ParseFile call. Matches NavBot's own NavPlaceDatabaseLoader (nav_place_loader.h) exactly:
// root section must be "NavPlaces", "Settings"/"Include" is skipped (not followed), entries
// with a key or value 2 chars or shorter are ignored, and overriding is opt-in per call.
ArrayList g_ParsePlaceList;
bool g_ParseValid;
bool g_ParseInSettings;
bool g_ParseAllowOverride;

bool ParsePlacesFile(const char[] path, ArrayList list, bool allowOverride)
{
	if (!FileExists(path)) { return false; }

	g_ParsePlaceList = list;
	g_ParseValid = false;
	g_ParseInSettings = false;
	g_ParseAllowOverride = allowOverride;

	SMCParser parser = new SMCParser();
	parser.OnEnterSection = SMC_OnEnterSection;
	parser.OnKeyValue = SMC_OnKeyValue;
	parser.OnLeaveSection = SMC_OnLeaveSection;

	int line, col;
	SMCError err = parser.ParseFile(path, line, col);
	delete parser;

	return err == SMCError_Okay;
}

public SMCResult SMC_OnEnterSection(SMCParser smc, const char[] name, bool quotes)
{
	if (!g_ParseValid)
	{
		if (StrEqual(name, "NavPlaces", false))
		{
			g_ParseValid = true;
			return SMCParse_Continue;
		}
	}

	if (g_ParseValid)
	{
		if (StrEqual(name, "Settings", false))
		{
			g_ParseInSettings = true;
			return SMCParse_Continue;
		}
	}

	return SMCParse_HaltFail;
}

public SMCResult SMC_OnKeyValue(SMCParser smc, const char[] key, const char[] value, bool keyQuotes, bool valueQuotes)
{
	if (g_ParseValid && g_ParseInSettings)
	{
		// "Include" -- not followed.
		return SMCParse_Continue;
	}

	if (strlen(key) <= 2 || strlen(value) <= 2)
	{
		return SMCParse_Continue;
	}

	if (g_ParseValid)
	{
		int existing = FindPlaceIndex(g_ParsePlaceList, key);

		if (existing != -1)
		{
			if (!g_ParseAllowOverride) { return SMCParse_Continue; }

			PlaceEntry entry;
			strcopy(entry.key, sizeof(entry.key), key);
			strcopy(entry.name, sizeof(entry.name), value);
			g_ParsePlaceList.SetArray(existing, entry);
		}
		else
		{
			PlaceEntry entry;
			strcopy(entry.key, sizeof(entry.key), key);
			strcopy(entry.name, sizeof(entry.name), value);
			g_ParsePlaceList.PushArray(entry);
		}
	}

	return SMCParse_Continue;
}

public SMCResult SMC_OnLeaveSection(SMCParser smc)
{
	if (g_ParseInSettings)
	{
		g_ParseInSettings = false;
	}

	return SMCParse_Continue;
}

int FindPlaceIndex(ArrayList list, const char[] key)
{
	for (int i = 0; i < list.Length; i++)
	{
		PlaceEntry entry;
		list.GetArray(i, entry);

		if (StrEqual(entry.key, key, false)) { return i; }
	}

	return -1;
}

public int SortPlacesByName(int index1, int index2, Handle array, Handle hndl)
{
	PlaceEntry e1, e2;
	ArrayList list = view_as<ArrayList>(array);
	list.GetArray(index1, e1);
	list.GetArray(index2, e2);
	return strcmp(e1.name, e2.name);
}

void ShowPlacesMenu(int client)
{
	if (g_ClientSection[client] != SECTION_PLACES)
	{
		ServerCommand("sm_nav_toggle_place_mode");
		g_PlaceModeOn = true;
		g_ClientSection[client] = SECTION_PLACES;
	}

	char defaultPath[PLATFORM_MAX_PATH], modPath[PLATFORM_MAX_PATH], mapPath[PLATFORM_MAX_PATH];
	GetDefaultPlacesPath(defaultPath, sizeof(defaultPath));
	GetModPlacesPath(modPath, sizeof(modPath));
	GetMapPlacesPath(mapPath, sizeof(mapPath));

	bool hasDefault = FileExists(defaultPath);
	bool hasMod = FileExists(modPath);
	bool hasMap = FileExists(mapPath);

	Menu menu = new Menu(MenuHandler_Places);
	menu.SetTitle("Places [Mode: %s]%s", g_PlaceModeOn ? "ON" : "OFF", g_CurrentPlaceName[0] != '\0' ? " [Selected]" : "");
	menu.AddItem("all", "All Places", (hasDefault || hasMod || hasMap) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("default", "Default Places", hasDefault ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem(hasMod ? "mod" : "createmod", hasMod ? "Mod Places" : "Create Mod Places");
	menu.AddItem(hasMap ? "map" : "createmap", hasMap ? "Map Places" : "Create Map Places");
	menu.AddItem("pickfrommap", "Pick From Map");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Places(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "default")) { ShowPlaceListMenu(client, PLACE_SOURCE_DEFAULT); }
		else if (StrEqual(info, "mod")) { ShowPlaceListMenu(client, PLACE_SOURCE_MOD); }
		else if (StrEqual(info, "map")) { ShowPlaceListMenu(client, PLACE_SOURCE_MAP); }
		else if (StrEqual(info, "all")) { ShowPlaceListMenu(client, PLACE_SOURCE_ALL); }
		else if (StrEqual(info, "pickfrommap")) { ShowPickFromMapMenu(client); }
		else if (StrEqual(info, "createmod"))
		{
			char path[PLATFORM_MAX_PATH];
			GetModPlacesPath(path, sizeof(path));

			if (CreatePlacesFile(client, path))
			{
				ShowApplyPlacesFileConfirm(client);
			}
			else
			{
				ShowPlacesMenu(client);
			}
		}
		else if (StrEqual(info, "createmap"))
		{
			char path[PLATFORM_MAX_PATH];
			GetMapPlacesPath(path, sizeof(path));

			if (CreatePlacesFile(client, path))
			{
				ShowApplyPlacesFileConfirm(client);
			}
			else
			{
				ShowPlacesMenu(client);
			}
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

// Directory should already exist from NavBot's own .smnav saving, but create it defensively.
bool CreatePlacesFile(int client, const char[] path)
{
	char dir[PLATFORM_MAX_PATH];
	strcopy(dir, sizeof(dir), path);
	int lastSlash = FindCharInString(dir, '/', true);

	if (lastSlash != -1)
	{
		dir[lastSlash] = '\0';

		if (!DirExists(dir))
		{
			CreateDirectory(dir, 511);
		}
	}

	KeyValues kv = new KeyValues("NavPlaces");
	kv.SetString("example1", "Example Place 1");
	kv.SetString("example2", "Example Place 2");

	bool success = kv.ExportToFile(path);
	delete kv;

	if (!success)
	{
		ReplyToCommand(client, "Failed to create \"%s\".", path);
	}

	return success;
}

void ShowApplyPlacesFileConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_ApplyPlacesFileConfirm);
	menu.SetTitle("Created. New places need sm_nav_save + a map reload to become usable. Do this now?");
	menu.AddItem("yes", "Yes, save and reload the map");
	menu.AddItem("no", "No, I'll do it later");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ApplyPlacesFileConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			char map[64];
			GetCurrentMap(map, sizeof(map));
			ServerCommand("sm_nav_save");
			ServerCommand("changelevel %s", map);
		}
		else
		{
			ShowPlacesMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowPickFromMapMenu(int client)
{
	Menu menu = new Menu(MenuHandler_PickFromMap);
	menu.SetTitle("Pick From Map -- aim at a labeled area");
	menu.AddItem("pick", "Pick Place");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_PickFromMap(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "pick"))
		{
			ServerCommand("sm_nav_place_pick");
			strcopy(g_CurrentPlaceKey, sizeof(g_CurrentPlaceKey), "");
			strcopy(g_CurrentPlaceName, sizeof(g_CurrentPlaceName), "(picked from map)");
			ShowPlaceApplyMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowPlacesMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowPlaceListMenu(int client, int source)
{
	ArrayList list = new ArrayList(sizeof(PlaceEntry));

	char path[PLATFORM_MAX_PATH];

	if (source == PLACE_SOURCE_DEFAULT)
	{
		GetDefaultPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, false);
	}
	else if (source == PLACE_SOURCE_MOD)
	{
		GetModPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, false);
	}
	else if (source == PLACE_SOURCE_MAP)
	{
		GetMapPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, false);
	}
	else
	{
		GetDefaultPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, false);
		GetModPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, false);
		GetMapPlacesPath(path, sizeof(path));
		ParsePlacesFile(path, list, true);
	}

	if (list.Length == 0)
	{
		ReplyToCommand(client, "No places found in this file.");
		delete list;
		ShowPlacesMenu(client);
		return;
	}

	list.SortCustom(SortPlacesByName);

	Menu menu = new Menu(MenuHandler_PlaceList);
	menu.SetTitle("Select Place");

	for (int i = 0; i < list.Length; i++)
	{
		PlaceEntry entry;
		list.GetArray(i, entry);
		menu.AddItem(entry.key, entry.name);
	}

	delete list;
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_PlaceList(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char key[64], name[128];
		menu.GetItem(position, key, sizeof(key), _, name, sizeof(name));

		strcopy(g_CurrentPlaceKey, sizeof(g_CurrentPlaceKey), key);
		strcopy(g_CurrentPlaceName, sizeof(g_CurrentPlaceName), name);

		ServerCommand("sm_nav_use_place %s", key);

		ShowPlaceApplyMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowPlacesMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowPlaceApplyMenu(int client)
{
	Menu menu = new Menu(MenuHandler_PlaceApply);
	menu.SetTitle("Place: %s", g_CurrentPlaceName);
	menu.AddItem("paint", g_PlacePaintingOn ? "Painting: ON" : "Painting: OFF");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_PlaceApply(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "paint"))
		{
			ServerCommand("sm_nav_toggle_place_painting");
			g_PlacePaintingOn = !g_PlacePaintingOn;

			if (g_PlacePaintingOn)
			{
				PrintToChat(client, "Look at a NavMesh to set Place: %s", g_CurrentPlaceName);
			}
			else
			{
				PrintToChat(client, "Painting Disabled");
			}

			ShowPlaceApplyMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack)
		{
			if (g_PlacePaintingOn)
			{
				ServerCommand("sm_nav_toggle_place_painting");
				g_PlacePaintingOn = false;
			}

			ShowPlacesMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

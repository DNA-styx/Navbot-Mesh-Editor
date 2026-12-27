/**
 * Unmeshed Teleporters: trigger_teleport entities with no off-mesh link between their start and
 * destination nav areas. Uses the same rules as sm_nav_auto_create_teleports.
 * Teleporters with no destination entity are skipped (broken in the map, not unmeshed).
 * Teleporters that cannot move players (no Clients or Everything spawnflag) are skipped.
 */

#define TELE_AREA_RADIUS 200.0
#define TELE_RECHECK_DELAY 1.0
#define TELE_ARRIVE_HEIGHT 8.0

// trigger_teleport spawnflags.
#define TELE_SF_CLIENTS 1
#define TELE_SF_EVERYTHING 64

enum struct UnmeshedTele
{
	int ref;
	float start[3];
	float end[3];
}

ArrayList g_UnmeshedTeles = null;
int g_PendingTeleIndex[MAXPLAYERS + 1];
bool g_TeleFromOffMesh[MAXPLAYERS + 1];

// Matches UtilHelpers::getWorldSpaceCenter for unrotated bounds.
void GetTeleWorldSpaceCenter(int entity, float center[3])
{
	float origin[3], mins[3], maxs[3];
	GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", origin);
	GetEntPropVector(entity, Prop_Send, "m_vecMins", mins);
	GetEntPropVector(entity, Prop_Send, "m_vecMaxs", maxs);

	for (int i = 0; i < 3; i++)
	{
		center[i] = origin[i] + (mins[i] + maxs[i]) * 0.5;
	}
}

// Matches CTraceFilterWorldAndPropsOnly: no entities, only the world and static props.
public bool TraceFilter_TeleGround(int entity, int contentsMask, any data)
{
	return false;
}

// Matches trace::getground: straight down to solid ground.
void GetTeleGround(const float point[3], float ground[3])
{
	float end[3];
	end = point;
	end[2] -= 16384.0;

	TR_TraceRayFilter(point, end, MASK_SOLID, RayType_EndPoint, TraceFilter_TeleGround);
	TR_GetEndPosition(ground);
}

int FindTeleTargetByName(const char[] name)
{
	char buffer[256];
	int max = GetMaxEntities();

	for (int i = MaxClients + 1; i < max; i++)
	{
		if (!IsValidEntity(i)) { continue; }

		GetEntPropString(i, Prop_Data, "m_iName", buffer, sizeof(buffer));
		if (StrEqual(buffer, name, false)) { return i; }
	}

	return -1;
}

void CheckUnmeshedTeleporters()
{
	if (g_UnmeshedTeles == null) { g_UnmeshedTeles = new ArrayList(sizeof(UnmeshedTele)); }
	g_UnmeshedTeles.Clear();

	if (!NavBotNavMesh.IsLoaded()) { return; }

	char target[256];
	float center[3];
	int entity = -1;

	while ((entity = FindEntityByClassname(entity, "trigger_teleport")) != -1)
	{
		int spawnflags = GetEntProp(entity, Prop_Data, "m_spawnflags");
		if (!(spawnflags & (TELE_SF_CLIENTS | TELE_SF_EVERYTHING))) { continue; }

		GetEntPropString(entity, Prop_Data, "m_target", target, sizeof(target));
		if (target[0] == '\0') { continue; }

		int dest = FindTeleTargetByName(target);
		if (dest == -1) { continue; }

		UnmeshedTele tele;
		tele.ref = EntIndexToEntRef(entity);

		GetTeleWorldSpaceCenter(entity, center);
		GetTeleGround(center, tele.start);
		GetTeleWorldSpaceCenter(dest, center);
		GetTeleGround(center, tele.end);

		Address startArea = NavBotNavMesh.GetNearestNavArea(tele.start, TELE_AREA_RADIUS, true, true);
		Address endArea = NavBotNavMesh.GetNearestNavArea(tele.end, TELE_AREA_RADIUS, true, true);

		if (startArea != Address_Null && endArea != Address_Null
			&& NavBotNavArea.GetOffMeshConnectionToArea(startArea, endArea) != Address_Null)
		{
			continue;
		}

		g_UnmeshedTeles.PushArray(tele);
	}
}

int GetUnmeshedTeleCount()
{
	CheckUnmeshedTeleporters();
	return g_UnmeshedTeles.Length;
}

void GetTeleLabel(int entity, char[] label, int maxlen)
{
	GetEntPropString(entity, Prop_Data, "m_iName", label, maxlen);
	if (label[0] == '\0') { Format(label, maxlen, "#%d", entity); }
}

void ShowUnmeshedTeleMenu(int client, bool fromOffMesh)
{
	g_ClientSection[client] = SECTION_TELEPORT;
	g_TeleFromOffMesh[client] = fromOffMesh;
	CheckUnmeshedTeleporters();

	Menu menu = new Menu(MenuHandler_UnmeshedTele);
	menu.SetTitle("Teleporters");
	menu.AddItem("auto", "Auto Create Teleports");
	menu.AddItem("showtriggers", "Show Triggers Toggle");

	UnmeshedTele tele;
	char info[8], label[96];

	for (int i = 0; i < g_UnmeshedTeles.Length; i++)
	{
		g_UnmeshedTeles.GetArray(i, tele);
		int entity = EntRefToEntIndex(tele.ref);
		if (entity == INVALID_ENT_REFERENCE) { continue; }

		GetTeleLabel(entity, label, sizeof(label));
		IntToString(i, info, sizeof(info));
		menu.AddItem(info, label);
	}

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

void ReturnFromUnmeshedTeleMenu(int client)
{
	if (g_TeleFromOffMesh[client]) { ShowOffMeshMenu(client); }
	else { ShowTopMenu(client); }
}

public int MenuHandler_UnmeshedTele(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "auto")) { ShowTeleAutoConfirm(client); }
		else if (StrEqual(info, "showtriggers"))
		{
			ServerCommand("showtriggers_toggle");
			ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
		}
		else { ShowTeleEntryMenu(client, StringToInt(info)); }
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ReturnFromUnmeshedTeleMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowTeleAutoConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_TeleAutoConfirm);
	menu.SetTitle("Auto-create links on every trigger_teleport on this map?");
	menu.AddItem("yes", "Yes, create them");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_TeleAutoConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_auto_create_teleports");
			CreateTimer(TELE_RECHECK_DELAY, Timer_TeleRecheck, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
		}
		else
		{
			ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

public Action Timer_TeleRecheck(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client == 0) { return Plugin_Stop; }

	if (GetUnmeshedTeleCount() == 0)
	{
		PrintToChat(client, "[NavBot Mesh Editor] All teleporters linked. Save the mesh to keep the change.");
		ReturnFromUnmeshedTeleMenu(client);
	}
	else
	{
		ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
	}

	return Plugin_Stop;
}

void ShowTeleEntryMenu(int client, int index)
{
	if (index < 0 || index >= g_UnmeshedTeles.Length)
	{
		ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
		return;
	}

	UnmeshedTele tele;
	g_UnmeshedTeles.GetArray(index, tele);
	int entity = EntRefToEntIndex(tele.ref);

	if (entity == INVALID_ENT_REFERENCE)
	{
		ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
		return;
	}

	g_PendingTeleIndex[client] = index;

	char label[96];
	GetTeleLabel(entity, label, sizeof(label));

	Menu menu = new Menu(MenuHandler_TeleEntry);
	menu.SetTitle("Teleporter %s", label);
	menu.AddItem("start", "Go to Start");
	menu.AddItem("dest", "Go to Destination");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_TeleEntry(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		int index = g_PendingTeleIndex[client];

		if (index >= 0 && index < g_UnmeshedTeles.Length)
		{
			UnmeshedTele tele;
			g_UnmeshedTeles.GetArray(index, tele);

			if (StrEqual(info, "start")) { SendClientToTelePoint(client, tele.start); }
			else { SendClientToTelePoint(client, tele.end); }
		}

		ShowTeleEntryMenu(client, index);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// Non-solid is applied before the move so the trigger does not fire on arrival.
void SendClientToTelePoint(int client, const float pos[3])
{
	if (!g_NonSolidOn)
	{
		ServerCommand("sm_navbot_tool_toggle_non_solid");
		ServerExecute();
		g_NonSolidOn = true;
	}

	float dest[3];
	dest = pos;
	dest[2] += TELE_ARRIVE_HEIGHT;

	TeleportEntity(client, dest, NULL_VECTOR, view_as<float>({ 0.0, 0.0, 0.0 }));
}

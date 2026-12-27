/**
 * Prerequisites: create/mark/delete/resize/team/task/toggle-condition editing.
 */

#define CACHE_MATCH_MAX_DIST 150.0

enum struct PrereqCacheEntry
{
	float origin[3];
	char classname[64];
	char taskInfo[8];
	float halfX;
	float halfY;
	float heightZ;
	int team;
	int goalEntity;
}

#define TOGGLE_CONDITION_ENTITY_TOGGLE_STATE 6
#define TS_AT_TOP 0
#define TS_AT_BOTTOM 1

bool g_bMarked = false;
float g_HalfX = 0.0;
float g_HalfY = 0.0;
float g_HeightZ = 0.0;

int g_PendingEntity = -1;
char g_PendingTaskInfo[8];
char g_PendingTaskLabel[32];
char g_PendingEntityClassname[64];

char g_CurrentGoalClassname[64];
int g_CurrentGoalEntity = -1;
int g_CurrentTeam = -2;
float g_CurrentOrigin[3];

int g_PendingToggleType = -1;
char g_PendingToggleLabel[32];
int g_PendingToggleEntity = -1;
char g_PendingToggleValue[8];

ArrayList g_PrereqCache = null;
int g_ActiveCacheIndex = -1;

int FindNearestCacheEntry(const float pos[3], float maxDist)
{
	int nearest = -1;
	float nearestDist = -1.0;

	for (int i = 0; i < g_PrereqCache.Length; i++)
	{
		PrereqCacheEntry entry;
		g_PrereqCache.GetArray(i, entry);

		float dist = GetVectorDistance(pos, entry.origin);

		if (dist > maxDist) { continue; }

		if (nearestDist < 0.0 || dist < nearestDist)
		{
			nearestDist = dist;
			nearest = i;
		}
	}

	return nearest;
}

void SyncActiveCacheEntry()
{
	if (g_ActiveCacheIndex == -1 || g_ActiveCacheIndex >= g_PrereqCache.Length) { return; }

	PrereqCacheEntry entry;
	entry.origin[0] = g_CurrentOrigin[0];
	entry.origin[1] = g_CurrentOrigin[1];
	entry.origin[2] = g_CurrentOrigin[2];
	strcopy(entry.classname, sizeof(entry.classname), g_CurrentGoalClassname);
	entry.goalEntity = g_CurrentGoalEntity;
	strcopy(entry.taskInfo, sizeof(entry.taskInfo), g_PendingTaskInfo);
	entry.halfX = g_HalfX;
	entry.halfY = g_HalfY;
	entry.heightZ = g_HeightZ;
	entry.team = g_CurrentTeam;
	g_PrereqCache.SetArray(g_ActiveCacheIndex, entry);
}

void ShowPrereqMenu(int client)
{
	g_ClientSection[client] = SECTION_PREREQ;

	if (g_hCvarSvCheats == null) { g_hCvarSvCheats = FindConVar("sv_cheats"); }
	if (g_hCvarNavEdit == null) { g_hCvarNavEdit = FindConVar("sm_nav_edit"); }
	if (g_hCvarPrereqEdit == null) { g_hCvarPrereqEdit = FindConVar("sm_nav_prerequisite_edit"); }

	bool editingEnabled = (g_hCvarNavEdit != null && g_hCvarNavEdit.BoolValue && g_hCvarPrereqEdit != null && g_hCvarPrereqEdit.BoolValue);

	Menu menu = new Menu(MenuHandler_Prereq);
	menu.SetTitle("Prerequisites%s%s", g_bMarked ? " [MARKED]" : "", editingEnabled ? "" : " [EDITING OFF]");

	char prereqLabel[32];
	Format(prereqLabel, sizeof(prereqLabel), "Prereq Edit: %s", (g_hCvarPrereqEdit != null && g_hCvarPrereqEdit.BoolValue) ? "ON" : "OFF");
	menu.AddItem("prereqedit", prereqLabel);

	menu.AddItem("create", "Create", (!editingEnabled || g_bMarked) ? ITEMDRAW_DISABLED : ITEMDRAW_DEFAULT);
	menu.AddItem("mark", "Mark Nearest", (editingEnabled && !g_bMarked) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("unmark", "Unmark", (editingEnabled && g_bMarked) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("edit", "Edit", g_bMarked ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Prereq(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "prereqedit"))
		{
			if (g_hCvarPrereqEdit != null) { g_hCvarPrereqEdit.SetBool(!g_hCvarPrereqEdit.BoolValue); }
			ShowPrereqMenu(client);
		}
		else if (StrEqual(info, "create"))
		{
			ServerCommand("sm_nav_prereq_create");

			GetClientAbsOrigin(client, g_CurrentOrigin);
			g_CurrentGoalClassname[0] = '\0';
			g_CurrentGoalEntity = -1;
			g_PendingTaskInfo[0] = '0'; g_PendingTaskInfo[1] = '\0';
			g_HalfX = 32.0;
			g_HalfY = 32.0;
			g_HeightZ = 72.0;
			g_CurrentTeam = -2;

			PrereqCacheEntry entry;
			entry.origin[0] = g_CurrentOrigin[0];
			entry.origin[1] = g_CurrentOrigin[1];
			entry.origin[2] = g_CurrentOrigin[2];
			entry.halfX = g_HalfX;
			entry.halfY = g_HalfY;
			entry.heightZ = g_HeightZ;
			entry.team = g_CurrentTeam;
			entry.goalEntity = -1;
			strcopy(entry.taskInfo, sizeof(entry.taskInfo), "0");
			g_ActiveCacheIndex = g_PrereqCache.PushArray(entry);

			ShowPrereqMenu(client);
		}
		else if (StrEqual(info, "mark"))
		{
			ServerCommand("sm_nav_prereq_mark");
			ServerCommand("sm_nav_prereq_draw_areas");
			g_bMarked = true;

			float pos[3];
			GetClientAbsOrigin(client, pos);
			int matched = FindNearestCacheEntry(pos, CACHE_MATCH_MAX_DIST);

			if (matched != -1)
			{
				PrereqCacheEntry entry;
				g_PrereqCache.GetArray(matched, entry);
				g_ActiveCacheIndex = matched;
				g_CurrentOrigin[0] = entry.origin[0];
				g_CurrentOrigin[1] = entry.origin[1];
				g_CurrentOrigin[2] = entry.origin[2];
				strcopy(g_CurrentGoalClassname, sizeof(g_CurrentGoalClassname), entry.classname);
				g_CurrentGoalEntity = entry.goalEntity;
				strcopy(g_PendingTaskInfo, sizeof(g_PendingTaskInfo), entry.taskInfo);
				g_HalfX = entry.halfX;
				g_HalfY = entry.halfY;
				g_HeightZ = entry.heightZ;
				g_CurrentTeam = entry.team;
			}
			else
			{
				g_ActiveCacheIndex = -1;
				g_CurrentGoalClassname[0] = '\0';
				g_CurrentGoalEntity = -1;
				g_PendingTaskInfo[0] = '0'; g_PendingTaskInfo[1] = '\0';
				g_HalfX = 32.0;
				g_HalfY = 32.0;
				g_HeightZ = 72.0;
				g_CurrentTeam = -2;
			}

			ShowPrereqMenu(client);
		}
		else if (StrEqual(info, "unmark"))
		{
			ServerCommand("sm_nav_prereq_mark");
			g_bMarked = false;
			g_ActiveCacheIndex = -1;
			ShowPrereqMenu(client);
		}
		else if (StrEqual(info, "edit"))
		{
			ShowEditMenu(client);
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

void ShowEditMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Edit);
	menu.SetTitle("Edit");
	menu.AddItem("size", "Resize");
	menu.AddItem("origin", "Move to here");
	menu.AddItem("team", "Set Team");
	menu.AddItem("task", "Set Task");

	if (StrEqual(g_CurrentGoalClassname, "func_door_rotating", false))
	{
		menu.AddItem("watchdoor", "Watch Door (stop re-trigger when closed)");
	}
	else if (StrEqual(g_CurrentGoalClassname, "func_breakable", false))
	{
		menu.AddItem("notoggle", "Toggle Not Required", ITEMDRAW_DISABLED);
	}

	menu.AddItem("toggle", "Toggle Condition");
	menu.AddItem("delete", "Delete");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Edit(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "size"))
		{
			ShowSizeMenu(client);
		}
		else if (StrEqual(info, "origin"))
		{
			ServerCommand("sm_nav_prereq_set_origin");
			ServerCommand("sm_nav_prereq_draw_areas");
			GetClientAbsOrigin(client, g_CurrentOrigin);
			SyncActiveCacheEntry();
			ShowEditMenu(client);
		}
		else if (StrEqual(info, "team"))
		{
			ShowTeamMenu(client);
		}
		else if (StrEqual(info, "task"))
		{
			ShowTaskMenu(client);
		}
		else if (StrEqual(info, "watchdoor"))
		{
			ShowWatchDoorMenu(client);
		}
		else if (StrEqual(info, "delete"))
		{
			ShowDeleteConfirm(client);
		}
		else if (StrEqual(info, "toggle"))
		{
			ShowToggleConditionsMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowPrereqMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowDeleteConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_DeleteConfirm);
	menu.SetTitle("Delete this prerequisite? This cannot be undone.");
	menu.AddItem("yes", "Yes, delete it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DeleteConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_prereq_delete");
			g_bMarked = false;

			if (g_ActiveCacheIndex != -1 && g_ActiveCacheIndex < g_PrereqCache.Length)
			{
				g_PrereqCache.Erase(g_ActiveCacheIndex);
			}

			g_ActiveCacheIndex = -1;
			ShowPrereqMenu(client);
		}
		else
		{
			ShowEditMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowTeamMenu(int client)
{
	if (!CheckTeamMenuSupported(client)) { return; }

	char name2[32], name3[32], nameAny[32];
	GetTeamDisplayName(2, name2, sizeof(name2));
	GetTeamDisplayName(3, name3, sizeof(name3));
	GetTeamDisplayName(-2, nameAny, sizeof(nameAny));

	char label2[40], label3[40], labelAny[40];
	Format(label2, sizeof(label2), "%s (#2)", name2);
	Format(label3, sizeof(label3), "%s (#3)", name3);
	Format(labelAny, sizeof(labelAny), "%s (#-2)", nameAny);

	Menu menu = new Menu(MenuHandler_Team);
	menu.SetTitle("Set Team");
	menu.AddItem("2", label2);
	menu.AddItem("3", label3);
	menu.AddItem("-2", labelAny);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Team(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_prereq_set_team %s", info);
		g_CurrentTeam = StringToInt(info);
		SyncActiveCacheEntry();
		ShowEditMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowTaskMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Task);
	menu.SetTitle("Set Task");
	menu.AddItem("0", "None");
	menu.AddItem("1", "Wait", ITEMDRAW_DISABLED);
	menu.AddItem("2", "Move To Pos", ITEMDRAW_DISABLED);
	menu.AddItem("3", "Destroy Entity");
	menu.AddItem("4", "Use Entity");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Task(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "3"))
		{
			ShowEntityTaskMenu(client, "3", "Destroy Entity");
			return 0;
		}

		if (StrEqual(info, "4"))
		{
			ShowEntityTaskMenu(client, "4", "Use Entity");
			return 0;
		}

		ServerCommand("sm_nav_prereq_set_task %s", info);
		strcopy(g_PendingTaskInfo, sizeof(g_PendingTaskInfo), info);
		g_CurrentGoalClassname[0] = '\0';
		SyncActiveCacheEntry();
		ShowTaskMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowEntityTaskMenu(int client, const char[] taskInfo, const char[] taskLabel)
{
	strcopy(g_PendingTaskInfo, sizeof(g_PendingTaskInfo), taskInfo);
	strcopy(g_PendingTaskLabel, sizeof(g_PendingTaskLabel), taskLabel);

	ServerCommand("sm_nav_prereq_set_task %s", taskInfo);

	Menu menu = new Menu(MenuHandler_EntityTask);
	menu.SetTitle("%s -- aim at entity then press Select", taskLabel);
	menu.AddItem("select", "Select");
	menu.AddItem("clear", "Clear");

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

// Not using NavBotModHelpers.IsEntityBreakable -- it reflects what bots break automatically
// while pathing, which is narrower than what's valid for a deliberately-targeted Destroy task.
bool IsDestroyableClassname(const char[] classname)
{
	if (StrContains(classname, "trigger_", false) == 0) { return false; }
	if (StrEqual(classname, "player", false)) { return false; }

	return true;
}

public int MenuHandler_EntityTask(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "clear"))
		{
			ReplyToCommand(client, "Not possible: no entity-only clear exists. Set task to None to reset fully.");
			ShowEntityTaskMenu(client, g_PendingTaskInfo, g_PendingTaskLabel);
			return 0;
		}

		g_TraceSkipCount = 0;
		int hitEntity = TraceEntityUnderCrosshair(client);

		if (hitEntity <= 0)
		{
			ReplyToCommand(client, "No entity found under your crosshair.");
			ShowEntityTaskMenu(client, g_PendingTaskInfo, g_PendingTaskLabel);
			return 0;
		}

		if (!IsAllowedForPendingTask(client, hitEntity))
		{
			ShowEntityTaskMenu(client, g_PendingTaskInfo, g_PendingTaskLabel);
			return 0;
		}

		ShowEntityConfirmMenu(client, hitEntity);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowTaskMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// Checks the entity against the pending task's rules. On success, stores it as the pending entity.
bool IsAllowedForPendingTask(int client, int entity)
{
	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	bool allowed;

	if (StrEqual(g_PendingTaskInfo, "3"))
	{
		allowed = IsDestroyableClassname(classname);
	}
	else
	{
		allowed = (StrContains(classname, "trigger_", false) != 0);
	}

	if (!allowed)
	{
		ReplyToCommand(client, "\"%s\" is not a valid entity type for %s.", classname, g_PendingTaskLabel);
		return false;
	}

	g_PendingEntity = entity;
	strcopy(g_PendingEntityClassname, sizeof(g_PendingEntityClassname), classname);
	return true;
}

void ShowEntityConfirmMenu(int client, int entity)
{
	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	Menu menu = new Menu(MenuHandler_EntityConfirm);
	menu.SetTitle("%s (%s) #%d -- set as goal entity?", name, classname, entity);
	menu.AddItem("yes", "Yes");
	menu.AddItem("no", "No");
	menu.AddItem("next", "Select Next", g_TraceSkipCount < TRACE_SKIP_MAX ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_EntityConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "next"))
		{
			int current = g_PendingEntity;
			int savedCount = g_TraceSkipCount;
			g_TraceSkip[g_TraceSkipCount++] = current;

			// Step past entities that aren't valid for this task until a valid one or nothing.
			int nextEntity = -1;

			while (g_TraceSkipCount <= TRACE_SKIP_MAX)
			{
				nextEntity = TraceEntityUnderCrosshair(client);

				if (nextEntity <= 0) { break; }
				if (IsAllowedForPendingTask(client, nextEntity)) { break; }
				if (g_TraceSkipCount == TRACE_SKIP_MAX) { nextEntity = -1; break; }

				g_TraceSkip[g_TraceSkipCount++] = nextEntity;
				nextEntity = -1;
			}

			if (nextEntity <= 0)
			{
				g_TraceSkipCount = savedCount;
				g_PendingEntity = current;
				ReplyToCommand(client, "No further valid entity behind this one.");
				ShowEntityConfirmMenu(client, current);
				return 0;
			}

			ShowEntityConfirmMenu(client, nextEntity);
			return 0;
		}

		g_TraceSkipCount = 0;

		if (StrEqual(info, "yes") && g_PendingEntity > 0)
		{
			ServerCommand("sm_nav_prereq_set_goal_entity %d", g_PendingEntity);
			strcopy(g_CurrentGoalClassname, sizeof(g_CurrentGoalClassname), g_PendingEntityClassname);
			g_CurrentGoalEntity = g_PendingEntity;
			SyncActiveCacheEntry();
			g_PendingEntity = -1;

			if (StrEqual(g_PendingTaskInfo, "3"))
			{
				ShowDestroyWeaponMenu(client);
				return 0;
			}

			ShowEditMenu(client);
			return 0;
		}
		else
		{
			g_PendingEntity = -1;
		}

		ShowEntityTaskMenu(client, g_PendingTaskInfo, g_PendingTaskLabel);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowDestroyWeaponMenu(int client)
{
	Menu menu = new Menu(MenuHandler_DestroyWeapon);
	menu.SetTitle("Destroy with?");
	menu.AddItem("any", "Any Weapon");
	menu.AddItem("melee", "Melee Only");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DestroyWeapon(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_prereq_set_goal_data %d", StrEqual(info, "melee") ? 1 : 0);

		ShowEditMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowToggleConditionsMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleConditions);
	menu.SetTitle("Toggle Conditions");
	menu.AddItem("set", "Set Condition");
	menu.AddItem("invert", "Invert Condition");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleConditions(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "set"))
		{
			ShowToggleTypeMenu(client);
		}
		else if (StrEqual(info, "invert"))
		{
			ServerCommand("sm_nav_prereq_set_toggle_condition -toggleinverted");
			ShowToggleConditionsMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowToggleTypeMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleType);
	menu.SetTitle("Toggle Condition Type");
	menu.AddItem("1", "Entity Exists");
	menu.AddItem("2", "Entity Alive");
	menu.AddItem("3", "Entity Enabled");
	menu.AddItem("4", "Entity Locked");
	menu.AddItem("8", "Entity Visible");
	menu.AddItem("5", "Entity Team");
	menu.AddItem("6", "Entity Toggle State");
	menu.AddItem("11", "Prop Door State");
	menu.AddItem("12", "Door Open");
	menu.AddItem("clear", "Clear");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleType(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		char label[32];
		menu.GetItem(position, info, sizeof(info), _, label, sizeof(label));

		if (StrEqual(info, "clear"))
		{
			ServerCommand("sm_nav_prereq_set_toggle_condition -clear");
			ShowToggleConditionsMenu(client);
			return 0;
		}

		g_PendingToggleType = StringToInt(info);
		strcopy(g_PendingToggleLabel, sizeof(g_PendingToggleLabel), label);

		if (g_CurrentGoalEntity > 0)
		{
			ShowToggleEntityChoiceMenu(client);
		}
		else
		{
			ShowToggleTraceMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowToggleConditionsMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowToggleEntityChoiceMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleEntityChoice);
	menu.SetTitle("%s -- which entity?", g_PendingToggleLabel);

	char taskLabel[64];
	Format(taskLabel, sizeof(taskLabel), "Use Task Entity (#%d %s)", g_CurrentGoalEntity, g_CurrentGoalClassname);
	menu.AddItem("task", taskLabel);
	menu.AddItem("pick", "Pick Different Entity");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleEntityChoice(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "task"))
		{
			g_PendingToggleEntity = g_CurrentGoalEntity;
			FinishToggleCondition(client);
		}
		else
		{
			ShowToggleTraceMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowToggleTraceMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleTrace);
	menu.SetTitle("%s -- aim at entity then press Select", g_PendingToggleLabel);
	menu.AddItem("select", "Select");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleTrace(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		g_TraceSkipCount = 0;
		int hitEntity = TraceEntityUnderCrosshair(client);

		if (hitEntity <= 0)
		{
			ReplyToCommand(client, "No entity found under your crosshair.");
			ShowToggleTraceMenu(client);
			return 0;
		}

		ShowToggleTraceConfirmMenu(client, hitEntity);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowToggleTraceConfirmMenu(int client, int entity)
{
	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	g_PendingToggleEntity = entity;

	Menu menu = new Menu(MenuHandler_ToggleTraceConfirm);
	menu.SetTitle("%s (%s) #%d -- use for %s?", name, classname, entity, g_PendingToggleLabel);
	menu.AddItem("yes", "Yes");
	menu.AddItem("no", "No");
	menu.AddItem("next", "Select Next", g_TraceSkipCount < TRACE_SKIP_MAX ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleTraceConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "next"))
		{
			int current = g_PendingToggleEntity;
			g_TraceSkip[g_TraceSkipCount++] = current;

			int nextEntity = TraceEntityUnderCrosshair(client);

			if (nextEntity <= 0)
			{
				g_TraceSkipCount--;
				ReplyToCommand(client, "No further entity behind this one.");
				ShowToggleTraceConfirmMenu(client, current);
				return 0;
			}

			ShowToggleTraceConfirmMenu(client, nextEntity);
			return 0;
		}

		g_TraceSkipCount = 0;

		if (StrEqual(info, "yes"))
		{
			FinishToggleCondition(client);
		}
		else
		{
			g_PendingToggleEntity = -1;
			ShowToggleTraceMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void FinishToggleCondition(int client)
{
	if (g_PendingToggleType == TC_TEAM)
	{
		ShowToggleTeamValueMenu(client);
	}
	else if (g_PendingToggleType == TC_TOGGLE_STATE)
	{
		ShowToggleStateValueMenu(client);
	}
	else if (g_PendingToggleType == TC_PROPDOOR_STATE)
	{
		ShowPropDoorStateValueMenu(client);
	}
	else
	{
		ServerCommand("sm_nav_prereq_set_toggle_condition -setentity %d -settoggletypebyid %d", g_PendingToggleEntity, g_PendingToggleType);
		g_PendingToggleEntity = -1;
		ShowToggleConditionsMenu(client);
	}
}

void ShowToggleTeamValueMenu(int client)
{
	if (!CheckTeamMenuSupported(client)) { return; }

	char name2[32], name3[32];
	GetTeamDisplayName(2, name2, sizeof(name2));
	GetTeamDisplayName(3, name3, sizeof(name3));

	char label2[40], label3[40];
	Format(label2, sizeof(label2), "%s (#2)", name2);
	Format(label3, sizeof(label3), "%s (#3)", name3);

	Menu menu = new Menu(MenuHandler_ToggleTeamValue);
	menu.SetTitle("Match team on entity #%d?", g_PendingToggleEntity);
	menu.AddItem("2", label2);
	menu.AddItem("3", label3);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleTeamValue(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		strcopy(g_PendingToggleValue, sizeof(g_PendingToggleValue), info);
		ServerCommand("sm_nav_prereq_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %s", g_PendingToggleEntity, g_PendingToggleType, g_PendingToggleValue);
		g_PendingToggleEntity = -1;
		ShowToggleConditionsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// m_eDoorState values from NAVMESH_SCRIPTING.md; reuses the toggle state handler.
void ShowPropDoorStateValueMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleStateValue);
	menu.SetTitle("Match prop door state on entity #%d?", g_PendingToggleEntity);
	menu.AddItem("0", "Closed (#0)");
	menu.AddItem("1", "Opening (#1)");
	menu.AddItem("2", "Open (#2)");
	menu.AddItem("3", "Closing (#3)");
	menu.AddItem("4", "Ajar (#4)");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

void ShowToggleStateValueMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ToggleStateValue);
	menu.SetTitle("Match toggle state on entity #%d?", g_PendingToggleEntity);
	menu.AddItem("0", "Open / Unpressed / At Top (#0)");
	menu.AddItem("1", "Closed / Pressed / At Bottom (#1)");
	menu.AddItem("2", "Opening / Going Up (#2)");
	menu.AddItem("3", "Closing / Going Down (#3)");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ToggleStateValue(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		strcopy(g_PendingToggleValue, sizeof(g_PendingToggleValue), info);
		ServerCommand("sm_nav_prereq_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %s", g_PendingToggleEntity, g_PendingToggleType, g_PendingToggleValue);
		g_PendingToggleEntity = -1;
		ShowToggleConditionsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowWatchDoorMenu(int client)
{
	char folder[32];
	GetGameFolderName(folder, sizeof(folder));

	if (!StrEqual(folder, "zps", false))
	{
		ReplyToCommand(client, "Watch Door not configured for game folder \"%s\".", folder);
		return;
	}

	Menu menu = new Menu(MenuHandler_WatchDoor);
	menu.SetTitle("Watch Door -- aim at func_door_rotating then press Select");
	menu.AddItem("select", "Select");
	menu.AddItem("clear", "Clear");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_WatchDoor(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "clear"))
		{
			ServerCommand("sm_nav_prereq_set_toggle_condition -clear");
			ShowWatchDoorMenu(client);
			return 0;
		}

		float eyePos[3], eyeAng[3];
		GetClientEyePosition(client, eyePos);
		GetClientEyeAngles(client, eyeAng);

		TR_TraceRayFilter(eyePos, eyeAng, MASK_ALL, RayType_Infinite, TraceFilter_EntityOnly, client);

		int hitEntity = -1;

		if (TR_DidHit())
		{
			hitEntity = TR_GetEntityIndex();
		}

		if (hitEntity <= 0)
		{
			ReplyToCommand(client, "No entity found under your crosshair.");
			ShowWatchDoorMenu(client);
			return 0;
		}

		char classname[64];
		GetEntityClassname(hitEntity, classname, sizeof(classname));

		if (!StrEqual(classname, "func_door_rotating", false))
		{
			ReplyToCommand(client, "\"%s\" is not func_door_rotating.", classname);
			ShowWatchDoorMenu(client);
			return 0;
		}

		g_PendingEntity = hitEntity;
		ShowWatchDoorConfirmMenu(client, hitEntity);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowWatchDoorConfirmMenu(int client, int entity)
{
	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	Menu menu = new Menu(MenuHandler_WatchDoorConfirm);
	menu.SetTitle("%s (func_door_rotating) #%d -- disable this prereq once...?", name, entity);
	menu.AddItem("closed", "...Closed");
	menu.AddItem("open", "...Open");
	menu.AddItem("no", "No, cancel");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_WatchDoorConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (g_PendingEntity > 0)
		{
			if (StrEqual(info, "closed"))
			{
				ServerCommand("sm_nav_prereq_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %d", g_PendingEntity, TOGGLE_CONDITION_ENTITY_TOGGLE_STATE, TS_AT_BOTTOM);
			}
			else if (StrEqual(info, "open"))
			{
				ServerCommand("sm_nav_prereq_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %d", g_PendingEntity, TOGGLE_CONDITION_ENTITY_TOGGLE_STATE, TS_AT_TOP);
			}
		}

		g_PendingEntity = -1;
		ShowWatchDoorMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ApplyBounds()
{
	ServerCommand("sm_nav_prereq_set_bounds %.1f %.1f 0 %.1f %.1f %.1f", -g_HalfX, -g_HalfY, g_HalfX, g_HalfY, g_HeightZ);
	ServerCommand("sm_nav_prereq_draw_areas");
	SyncActiveCacheEntry();
}

void ShowSizeMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Size);
	menu.SetTitle("Change Size");

	menu.AddItem("x+", "X+");
	menu.AddItem("x-", "X-");
	menu.AddItem("y+", "Y+");
	menu.AddItem("y-", "Y-");
	menu.AddItem("z+", "Z+");
	menu.AddItem("z-", "Z-");

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Size(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "x+")) { g_HalfX += SIZE_STEP; }
		else if (StrEqual(info, "x-")) { g_HalfX = (g_HalfX - SIZE_STEP < 0.0) ? 0.0 : g_HalfX - SIZE_STEP; }
		else if (StrEqual(info, "y+")) { g_HalfY += SIZE_STEP; }
		else if (StrEqual(info, "y-")) { g_HalfY = (g_HalfY - SIZE_STEP < 0.0) ? 0.0 : g_HalfY - SIZE_STEP; }
		else if (StrEqual(info, "z+")) { g_HeightZ += SIZE_STEP; }
		else if (StrEqual(info, "z-")) { g_HeightZ = (g_HeightZ - SIZE_STEP < 0.0) ? 0.0 : g_HeightZ - SIZE_STEP; }

		ApplyBounds();
		ShowSizeMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

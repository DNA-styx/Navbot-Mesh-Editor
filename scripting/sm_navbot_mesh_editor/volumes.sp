/**
 * Volumes (nav blockers): create/select/delete/resize/team/toggle-condition editing.
 */

bool g_BlockerSelected = false;
float g_BlockerHalfX = 0.0;
float g_BlockerHalfY = 0.0;
float g_BlockerHeightZ = 0.0;
int g_PendingBlockerToggleType = -1;
char g_PendingBlockerToggleLabel[32];
int g_PendingBlockerToggleEntity = -1;
char g_PendingBlockerToggleValue[8];

void ShowBlockerMenu(int client)
{
	g_ClientSection[client] = SECTION_VOLUME;

	if (g_hCvarVolumeEdit == null) { g_hCvarVolumeEdit = FindConVar("sm_nav_volume_edit"); }

	Menu menu = new Menu(MenuHandler_Blocker);
	menu.SetTitle("Volumes%s%s", g_BlockerSelected ? " [SELECTED]" : "", (g_hCvarVolumeEdit != null && g_hCvarVolumeEdit.BoolValue) ? "" : " [EDITING OFF]");

	bool volumeEditingEnabled = (g_hCvarVolumeEdit != null && g_hCvarVolumeEdit.BoolValue);

	char editLabel[32];
	Format(editLabel, sizeof(editLabel), "Volume Edit: %s", volumeEditingEnabled ? "ON" : "OFF");
	menu.AddItem("voledit", editLabel);

	menu.AddItem("create", "Create", (!volumeEditingEnabled || g_BlockerSelected) ? ITEMDRAW_DISABLED : ITEMDRAW_DEFAULT);
	menu.AddItem("selectnearest", "Select Nearest", (volumeEditingEnabled && !g_BlockerSelected) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("deselect", "Deselect", (volumeEditingEnabled && g_BlockerSelected) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("conflicts", "Check For Conflicts", volumeEditingEnabled ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("edit", "Edit", (volumeEditingEnabled && g_BlockerSelected) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Blocker(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "voledit"))
		{
			if (g_hCvarVolumeEdit != null) { g_hCvarVolumeEdit.SetBool(!g_hCvarVolumeEdit.BoolValue); }
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "create"))
		{
			// Create does not select the volume; NavBot gives it 64x64x64 bounds by default.
			ServerCommand("sm_nav_volume_create");
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "selectnearest"))
		{
			// Select is a toggle on the aimed volume, so it is only offered while nothing is selected.
			ServerCommand("sm_nav_volume_select");
			g_BlockerHalfX = 64.0;
			g_BlockerHalfY = 64.0;
			g_BlockerHeightZ = 64.0;
			ReplyToCommand(client, "Selected. Size assumed 64x64x64 (NavBot default).");
			g_BlockerSelected = true;
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "deselect"))
		{
			ServerCommand("sm_nav_volume_deselect");
			g_BlockerSelected = false;
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "conflicts"))
		{
			ServerCommand("sm_nav_volume_check_for_conflicts");
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "edit"))
		{
			ShowBlockerEditMenu(client);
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

void ShowBlockerEditMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerEdit);
	menu.SetTitle("Edit Volume");
	menu.AddItem("resize", "Resize");
	menu.AddItem("origin", "Move to here");
	menu.AddItem("team", "Set Blocked Team");
	menu.AddItem("toggle", "Toggle Conditions");
	menu.AddItem("showtarget", "Show Target Entity (10s)");
	menu.AddItem("delete", "Delete");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerEdit(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "resize"))
		{
			ShowBlockerResizeMenu(client);
		}
		else if (StrEqual(info, "origin"))
		{
			ServerCommand("sm_nav_volume_set_origin");
			ShowBlockerEditMenu(client);
		}
		else if (StrEqual(info, "team"))
		{
			ShowBlockerTeamMenu(client);
		}
		else if (StrEqual(info, "toggle"))
		{
			ShowBlockerToggleConditionsMenu(client);
		}
		else if (StrEqual(info, "showtarget"))
		{
			ServerCommand("sm_nav_volume_show_target_entity");
			ShowBlockerEditMenu(client);
		}
		else if (StrEqual(info, "delete"))
		{
			ShowBlockerDeleteConfirm(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerDeleteConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerDeleteConfirm);
	menu.SetTitle("Delete this volume? This cannot be undone.");
	menu.AddItem("yes", "Yes, delete it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerDeleteConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_volume_delete");
			g_BlockerSelected = false;
			ShowBlockerMenu(client);
		}
		else
		{
			ShowBlockerEditMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ApplyBlockerBounds()
{
	ServerCommand("sm_nav_volume_set_bounds %.1f %.1f 0 %.1f %.1f %.1f", -g_BlockerHalfX, -g_BlockerHalfY, g_BlockerHalfX, g_BlockerHalfY, g_BlockerHeightZ);
	ServerCommand("sm_nav_volume_draw_areas");
}

void ShowBlockerResizeMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerResize);
	menu.SetTitle("Resize Volume");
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

public int MenuHandler_BlockerResize(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "x+")) { g_BlockerHalfX += SIZE_STEP; }
		else if (StrEqual(info, "x-")) { g_BlockerHalfX = (g_BlockerHalfX - SIZE_STEP < SIZE_STEP) ? SIZE_STEP : g_BlockerHalfX - SIZE_STEP; }
		else if (StrEqual(info, "y+")) { g_BlockerHalfY += SIZE_STEP; }
		else if (StrEqual(info, "y-")) { g_BlockerHalfY = (g_BlockerHalfY - SIZE_STEP < SIZE_STEP) ? SIZE_STEP : g_BlockerHalfY - SIZE_STEP; }
		else if (StrEqual(info, "z+")) { g_BlockerHeightZ += SIZE_STEP; }
		else if (StrEqual(info, "z-")) { g_BlockerHeightZ = (g_BlockerHeightZ - SIZE_STEP < SIZE_STEP) ? SIZE_STEP : g_BlockerHeightZ - SIZE_STEP; }

		ApplyBlockerBounds();
		ShowBlockerResizeMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerTeamMenu(int client)
{
	if (!CheckTeamMenuSupported(client)) { return; }

	char name2[32], name3[32], nameAny[32];
	GetTeamDisplayName(2, name2, sizeof(name2));
	GetTeamDisplayName(3, name3, sizeof(name3));
	GetTeamDisplayName(-2, nameAny, sizeof(nameAny));

	char label2[40], label3[40], labelAny[48];
	Format(label2, sizeof(label2), "%s (#2)", name2);
	Format(label3, sizeof(label3), "%s (#3)", name3);
	Format(labelAny, sizeof(labelAny), "%s / Neutral (#-2)", nameAny);

	Menu menu = new Menu(MenuHandler_BlockerTeam);
	menu.SetTitle("Set Volume Team (actually blocks this team)");
	menu.AddItem("2", label2);
	menu.AddItem("3", label3);
	menu.AddItem("-2", labelAny);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerTeam(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_volume_set_team %s", info);
		ShowBlockerEditMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerToggleConditionsMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerToggleConditions);
	menu.SetTitle("Toggle Conditions");
	menu.AddItem("set", "Set Condition");
	menu.AddItem("invert", "Invert Condition");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerToggleConditions(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "set"))
		{
			ShowBlockerToggleTypeMenu(client);
		}
		else if (StrEqual(info, "invert"))
		{
			ServerCommand("sm_nav_volume_set_toggle_condition -toggleinverted");
			ShowBlockerToggleConditionsMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerEditMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerToggleTypeMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerToggleType);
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

public int MenuHandler_BlockerToggleType(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		char label[32];
		menu.GetItem(position, info, sizeof(info), _, label, sizeof(label));

		if (StrEqual(info, "clear"))
		{
			ServerCommand("sm_nav_volume_set_toggle_condition -clear");
			ShowBlockerToggleConditionsMenu(client);
			return 0;
		}

		g_PendingBlockerToggleType = StringToInt(info);
		strcopy(g_PendingBlockerToggleLabel, sizeof(g_PendingBlockerToggleLabel), label);
		ShowBlockerToggleTraceMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerToggleConditionsMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerToggleTraceMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerToggleTrace);
	menu.SetTitle("%s -- aim at entity then press Select", g_PendingBlockerToggleLabel);
	menu.AddItem("select", "Select");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

// Triggers are FSOLID_NOT_SOLID so a normal trace never hits them -- confirmed, not our own
// guess. This clips the aim ray directly against each trigger_* entity instead, since a scene
// trace can't discover them the normal way. Distance capped at ~2x player height (150 units).
int FindTriggerUnderCrosshair(int client)
{
	float eyePos[3], eyeAng[3], dir[3], endPos[3];
	GetClientEyePosition(client, eyePos);
	GetClientEyeAngles(client, eyeAng);
	GetAngleVectors(eyeAng, dir, NULL_VECTOR, NULL_VECTOR);

	for (int i = 0; i < 3; i++)
	{
		endPos[i] = eyePos[i] + (dir[i] * 150.0);
	}

	int closest = -1;
	float closestFraction = 1.0;

	int maxEnt = GetMaxEntities();

	for (int ent = 1; ent <= maxEnt; ent++)
	{
		if (!IsValidEntity(ent)) { continue; }

		char classname[64];
		GetEntityClassname(ent, classname, sizeof(classname));

		if (StrContains(classname, "trigger_", false) != 0) { continue; }
		if (IsTraceSkipped(ent)) { continue; }

		TR_ClipRayToEntity(eyePos, endPos, MASK_ALL, RayType_EndPoint, ent);

		if (TR_DidHit())
		{
			float fraction = TR_GetFraction();

			if (fraction < closestFraction)
			{
				closestFraction = fraction;
				closest = ent;
			}
		}
	}

	return closest;
}

int TraceBlockerToggleEntity(int client)
{
	int hitEntity = TraceEntityUnderCrosshair(client);

	if (hitEntity <= 0)
	{
		hitEntity = FindTriggerUnderCrosshair(client);
	}

	return hitEntity;
}

public int MenuHandler_BlockerToggleTrace(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		g_TraceSkipCount = 0;
		int hitEntity = TraceBlockerToggleEntity(client);

		if (hitEntity <= 0)
		{
			ReplyToCommand(client, "No entity found under your crosshair.");
			ShowBlockerToggleTraceMenu(client);
			return 0;
		}

		ShowBlockerToggleConfirmMenu(client, hitEntity);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerToggleConfirmMenu(int client, int entity)
{
	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	g_PendingBlockerToggleEntity = entity;

	Menu menu = new Menu(MenuHandler_BlockerToggleConfirm);
	menu.SetTitle("%s (%s) #%d -- use for %s?", name, classname, entity, g_PendingBlockerToggleLabel);
	menu.AddItem("yes", "Yes");
	menu.AddItem("no", "No");
	menu.AddItem("next", "Select Next", g_TraceSkipCount < TRACE_SKIP_MAX ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerToggleConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "next"))
		{
			int current = g_PendingBlockerToggleEntity;
			g_TraceSkip[g_TraceSkipCount++] = current;

			int nextEntity = TraceBlockerToggleEntity(client);

			if (nextEntity <= 0)
			{
				g_TraceSkipCount--;
				ReplyToCommand(client, "No further entity behind this one.");
				ShowBlockerToggleConfirmMenu(client, current);
				return 0;
			}

			ShowBlockerToggleConfirmMenu(client, nextEntity);
			return 0;
		}

		g_TraceSkipCount = 0;

		if (StrEqual(info, "yes"))
		{
			if (g_PendingBlockerToggleType == TC_TEAM)
			{
				ShowBlockerToggleTeamValueMenu(client);
			}
			else if (g_PendingBlockerToggleType == TC_TOGGLE_STATE)
			{
				ShowBlockerToggleStateValueMenu(client);
			}
			else if (g_PendingBlockerToggleType == TC_PROPDOOR_STATE)
			{
				ShowBlockerPropDoorStateValueMenu(client);
			}
			else
			{
				ServerCommand("sm_nav_volume_set_toggle_condition -setentity %d -settoggletypebyid %d", g_PendingBlockerToggleEntity, g_PendingBlockerToggleType);
				g_PendingBlockerToggleEntity = -1;
				ShowBlockerToggleConditionsMenu(client);
			}
		}
		else
		{
			g_PendingBlockerToggleEntity = -1;
			ShowBlockerToggleTraceMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowBlockerToggleTeamValueMenu(int client)
{
	if (!CheckTeamMenuSupported(client)) { return; }

	char name2[32], name3[32];
	GetTeamDisplayName(2, name2, sizeof(name2));
	GetTeamDisplayName(3, name3, sizeof(name3));

	char label2[40], label3[40];
	Format(label2, sizeof(label2), "%s (#2)", name2);
	Format(label3, sizeof(label3), "%s (#3)", name3);

	Menu menu = new Menu(MenuHandler_BlockerToggleTeamValue);
	menu.SetTitle("Match team on entity #%d?", g_PendingBlockerToggleEntity);
	menu.AddItem("2", label2);
	menu.AddItem("3", label3);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerToggleTeamValue(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		strcopy(g_PendingBlockerToggleValue, sizeof(g_PendingBlockerToggleValue), info);
		ServerCommand("sm_nav_volume_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %s", g_PendingBlockerToggleEntity, g_PendingBlockerToggleType, g_PendingBlockerToggleValue);
		g_PendingBlockerToggleEntity = -1;
		ShowBlockerToggleConditionsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

// m_eDoorState values from NAVMESH_SCRIPTING.md; reuses the toggle state handler.
void ShowBlockerPropDoorStateValueMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerToggleStateValue);
	menu.SetTitle("Match prop door state on entity #%d?", g_PendingBlockerToggleEntity);
	menu.AddItem("0", "Closed (#0)");
	menu.AddItem("1", "Opening (#1)");
	menu.AddItem("2", "Open (#2)");
	menu.AddItem("3", "Closing (#3)");
	menu.AddItem("4", "Ajar (#4)");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

void ShowBlockerToggleStateValueMenu(int client)
{
	Menu menu = new Menu(MenuHandler_BlockerToggleStateValue);
	menu.SetTitle("Match toggle state on entity #%d?", g_PendingBlockerToggleEntity);
	menu.AddItem("0", "Open / Unpressed / At Top (#0)");
	menu.AddItem("1", "Closed / Pressed / At Bottom (#1)");
	menu.AddItem("2", "Opening / Going Up (#2)");
	menu.AddItem("3", "Closing / Going Down (#3)");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_BlockerToggleStateValue(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		strcopy(g_PendingBlockerToggleValue, sizeof(g_PendingBlockerToggleValue), info);
		ServerCommand("sm_nav_volume_set_toggle_condition -setentity %d -settoggletypebyid %d -setintdata %s", g_PendingBlockerToggleEntity, g_PendingBlockerToggleType, g_PendingBlockerToggleValue);
		g_PendingBlockerToggleEntity = -1;
		ShowBlockerToggleConditionsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowBlockerToggleTypeMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

/**
 * Elevators: create/select/delete/team/type, floor management, and per-floor config.
 */

// func_elevator excluded: recognized but not implemented by NavBot.
static const char g_ElevatorClassnames[][] = { "func_door", "func_movelinear", "func_tracktrain" };

// Select/Clear are one-way, not a toggle.
bool g_ElevatorSelected = false;
int g_PendingElevatorEntity = -1;
char g_PendingButtonKind[8];

void ShowElevatorMenu(int client)
{
	g_ClientSection[client] = SECTION_ELEVATOR;

	if (g_hCvarElevatorEdit == null) { g_hCvarElevatorEdit = FindConVar("sm_nav_elevator_edit"); }

	Menu menu = new Menu(MenuHandler_Elevator);
	menu.SetTitle("Elevators%s", g_ElevatorSelected ? " [SELECTED]" : "");

	char editLabel[32];
	Format(editLabel, sizeof(editLabel), "Elevator Edit: %s", (g_hCvarElevatorEdit != null && g_hCvarElevatorEdit.BoolValue) ? "ON" : "OFF");
	menu.AddItem("elevedit", editLabel);

	menu.AddItem("create", "Create", g_ElevatorSelected ? ITEMDRAW_DISABLED : ITEMDRAW_DEFAULT);
	menu.AddItem("selectnearest", "Select Nearest");
	menu.AddItem("clearselect", "Clear Selection", g_ElevatorSelected ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("settings", "Edit", g_ElevatorSelected ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.AddItem("floors", "Floors", g_ElevatorSelected ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Elevator(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "elevedit"))
		{
			if (g_hCvarElevatorEdit != null) { g_hCvarElevatorEdit.SetBool(!g_hCvarElevatorEdit.BoolValue); }
			ShowElevatorMenu(client);
		}
		else if (StrEqual(info, "create"))
		{
			ShowElevatorCreateTraceMenu(client);
		}
		else if (StrEqual(info, "selectnearest"))
		{
			ServerCommand("sm_nav_elevator_select_nearest");
			g_ElevatorSelected = true;
			ShowElevatorMenu(client);
		}
		else if (StrEqual(info, "clearselect"))
		{
			ServerCommand("sm_nav_elevator_clear_selection");
			g_ElevatorSelected = false;
			ShowElevatorMenu(client);
		}
		else if (StrEqual(info, "settings"))
		{
			ShowElevatorSettingsMenu(client);
		}
		else if (StrEqual(info, "floors"))
		{
			ShowElevatorFloorsMenu(client);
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

void ShowElevatorCreateTraceMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorCreateTrace);
	menu.SetTitle("Create Elevator -- aim at Elevator then press Select.");
	menu.AddItem("select", "Select");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorCreateTrace(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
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
			ShowElevatorCreateTraceMenu(client);
			return 0;
		}

		char classname[64];
		GetEntityClassname(hitEntity, classname, sizeof(classname));

		bool allowed = false;

		for (int i = 0; i < sizeof(g_ElevatorClassnames); i++)
		{
			if (StrEqual(classname, g_ElevatorClassnames[i], false)) { allowed = true; break; }
		}

		if (!allowed)
		{
			ReplyToCommand(client, "\"%s\" is not a supported elevator classname (func_door / func_movelinear / func_tracktrain).", classname);
			ShowElevatorCreateTraceMenu(client);
			return 0;
		}

		g_PendingElevatorEntity = hitEntity;
		ShowElevatorCreateConfirmMenu(client, hitEntity, classname);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorCreateConfirmMenu(int client, int entity, const char[] classname)
{
	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	Menu menu = new Menu(MenuHandler_ElevatorCreateConfirm);
	menu.SetTitle("%s (%s) #%d -- create elevator for this entity?", name, classname, entity);
	menu.AddItem("yes", "Yes");
	menu.AddItem("no", "No");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorCreateConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes") && g_PendingElevatorEntity > 0)
		{
			ServerCommand("sm_nav_elevator_create %d", g_PendingElevatorEntity);
		}
		else
		{
		}

		g_PendingElevatorEntity = -1;
		ShowElevatorMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorFloorsMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorFloors);
	menu.SetTitle("Floors -- aim at the nav area inside the elevator");
	menu.AddItem("add", "Add Floor Here");
	menu.AddItem("delete", "Delete Floor Here");
	menu.AddItem("deleteall", "Delete All Floors");
	menu.AddItem("configure", "Configure Floor Here");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorFloors(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "add"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ServerCommand("sm_nav_elevator_add_floor");
			ShowElevatorFloorsMenu(client);
		}
		else if (StrEqual(info, "delete"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ServerCommand("sm_nav_elevator_delete_marked_floor");
			ShowElevatorFloorsMenu(client);
		}
		else if (StrEqual(info, "deleteall"))
		{
			ShowElevatorDeleteAllFloorsConfirm(client);
		}
		else if (StrEqual(info, "configure"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ShowElevatorFloorConfigMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorDeleteAllFloorsConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorDeleteAllFloorsConfirm);
	menu.SetTitle("Delete ALL floors on this elevator? This cannot be undone.");
	menu.AddItem("yes", "Yes, delete all");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorDeleteAllFloorsConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_elevator_delete_all_floors");
		}
		else
		{
		}

		ShowElevatorFloorsMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorFloorConfigMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorFloorConfig);
	menu.SetTitle("Configure Floor (last marked)");
	menu.AddItem("callbutton", "Set Call Button");
	menu.AddItem("usebutton", "Set Use Button");
	menu.AddItem("shootable", "Toggle Shootable/Useable Button");
	menu.AddItem("waitpos", "Set Wait Position (here)");
	menu.AddItem("floorpos", "Set Floor Position -- no toggle state (tracktrain/movelinear)");
	menu.AddItem("togglestate", "Set Toggle State -- func_door only");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorFloorConfig(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "callbutton"))
		{
			ShowElevatorButtonTraceMenu(client, "call");
		}
		else if (StrEqual(info, "usebutton"))
		{
			ShowElevatorButtonTraceMenu(client, "use");
		}
		else if (StrEqual(info, "shootable"))
		{
			ServerCommand("sm_nav_elevator_toggle_floor_shootable_button");
			ShowElevatorFloorConfigMenu(client);
		}
		else if (StrEqual(info, "waitpos"))
		{
			ServerCommand("sm_nav_elevator_set_floor_wait_position");
			ShowElevatorFloorConfigMenu(client);
		}
		else if (StrEqual(info, "floorpos"))
		{
			ServerCommand("sm_nav_elevator_set_floor_position center");
			ShowElevatorFloorConfigMenu(client);
		}
		else if (StrEqual(info, "togglestate"))
		{
			ShowElevatorToggleStateMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorFloorsMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorButtonTraceMenu(int client, const char[] buttonKind)
{
	strcopy(g_PendingButtonKind, sizeof(g_PendingButtonKind), buttonKind);

	Menu menu = new Menu(MenuHandler_ElevatorButtonTrace);
	menu.SetTitle("Set %s Button -- aim at the button then press Select", buttonKind);
	menu.AddItem("select", "Select");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorButtonTrace(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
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
			ShowElevatorButtonTraceMenu(client, g_PendingButtonKind);
			return 0;
		}

		ShowElevatorButtonConfirmMenu(client, hitEntity);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorFloorConfigMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorButtonConfirmMenu(int client, int entity)
{
	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	char name[64];
	GetEntPropString(entity, Prop_Data, "m_iName", name, sizeof(name));

	if (name[0] == '\0') { strcopy(name, sizeof(name), "<no targetname>"); }

	g_PendingElevatorEntity = entity;

	Menu menu = new Menu(MenuHandler_ElevatorButtonConfirm);
	menu.SetTitle("%s (%s) #%d -- use as %s button?", name, classname, entity, g_PendingButtonKind);
	menu.AddItem("yes", "Yes");
	menu.AddItem("no", "No");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorButtonConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes") && g_PendingElevatorEntity > 0)
		{
			if (StrEqual(g_PendingButtonKind, "call"))
			{
				ServerCommand("sm_nav_elevator_set_floor_call_button %d", g_PendingElevatorEntity);
			}
			else
			{
				ServerCommand("sm_nav_elevator_set_floor_use_button %d", g_PendingElevatorEntity);
			}

		}
		else
		{
		}

		g_PendingElevatorEntity = -1;
		ShowElevatorFloorConfigMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorToggleStateMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorToggleState);
	menu.SetTitle("Set Floor Toggle State (func_door/func_movelinear only)");
	menu.AddItem("0", "0 - End Position");
	menu.AddItem("1", "1 - Start Position");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorToggleState(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_elevator_set_floor_toggle_state %s", info);
		ShowElevatorFloorConfigMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorFloorConfigMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorSettingsMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorSettings);
	menu.SetTitle("Elevator Settings");
	menu.AddItem("updatepos", "Update Position");
	menu.AddItem("team", "Set Team");
	menu.AddItem("toggletype", "Toggle Type (Manual/Automatic)");
	menu.AddItem("floordist", "Set Floor Detection Distance");
	menu.AddItem("delete", "Delete");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorSettings(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "delete"))
		{
			ShowElevatorDeleteConfirm(client);
		}
		else if (StrEqual(info, "updatepos"))
		{
			ServerCommand("sm_nav_elevator_update_position");
			ShowElevatorSettingsMenu(client);
		}
		else if (StrEqual(info, "team"))
		{
			ShowElevatorTeamMenu(client);
		}
		else if (StrEqual(info, "toggletype"))
		{
			ServerCommand("sm_nav_elevator_toggle_type");
			ShowElevatorSettingsMenu(client);
		}
		else if (StrEqual(info, "floordist"))
		{
			ShowElevatorFloorDistMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorDeleteConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorDeleteConfirm);
	menu.SetTitle("Delete this elevator? This cannot be undone.");
	menu.AddItem("yes", "Yes, delete it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorDeleteConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_elevator_delete");
			g_ElevatorSelected = false;
			ShowElevatorMenu(client);
		}
		else
		{
			ShowElevatorSettingsMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorTeamMenu(int client)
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

	Menu menu = new Menu(MenuHandler_ElevatorTeam);
	menu.SetTitle("Set Elevator Team");
	menu.AddItem("2", label2);
	menu.AddItem("3", label3);
	menu.AddItem("-2", labelAny);
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorTeam(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_elevator_set_team %s", info);
		ShowElevatorSettingsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorSettingsMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowElevatorFloorDistMenu(int client)
{
	Menu menu = new Menu(MenuHandler_ElevatorFloorDist);
	menu.SetTitle("Floor Detection Distance (default 48)");
	menu.AddItem("48", "Reset to Default (48)");
	menu.AddItem("24", "Set 24");
	menu.AddItem("96", "Set 96");
	menu.AddItem("128", "Set 128");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ElevatorFloorDist(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		ServerCommand("sm_nav_elevator_set_floor_detection_distance %s", info);
		ShowElevatorSettingsMenu(client);
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowElevatorSettingsMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}


/**
 * Server Setup menu: cheats and nav edit toggles.
 */

void ShowSetupMenu(int client)
{
	if (g_hCvarSvCheats == null) { g_hCvarSvCheats = FindConVar("sv_cheats"); }
	if (g_hCvarNavEdit == null) { g_hCvarNavEdit = FindConVar("sm_nav_edit"); }
	if (g_hCvarPrereqEdit == null) { g_hCvarPrereqEdit = FindConVar("sm_nav_prerequisite_edit"); }

	Menu menu = new Menu(MenuHandler_Setup);
	menu.SetTitle("Server Setup");

	char cheatsLabel[32], navLabel[32];
	Format(cheatsLabel, sizeof(cheatsLabel), "Cheats: %s", (g_hCvarSvCheats != null && g_hCvarSvCheats.BoolValue) ? "ON" : "OFF");
	Format(navLabel, sizeof(navLabel), "Nav Edit: %s", (g_hCvarNavEdit != null && g_hCvarNavEdit.BoolValue) ? "ON" : "OFF");

	menu.AddItem("cheats", cheatsLabel);
	menu.AddItem("navedit", navLabel);
	menu.AddItem("roundrestart", "Force Round Restart");
	menu.AddItem("showtriggers", "Show Triggers Toggle");
	menu.AddItem("reloadcfg", "Reload .cfg");
	menu.AddItem("unload", "Unload Plugin");

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Setup(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "cheats"))
		{
			if (g_hCvarSvCheats != null) { g_hCvarSvCheats.SetBool(!g_hCvarSvCheats.BoolValue); }
			ShowSetupMenu(client);
		}
		else if (StrEqual(info, "navedit"))
		{
			if (g_hCvarNavEdit != null) { g_hCvarNavEdit.SetBool(!g_hCvarNavEdit.BoolValue); }
			ShowSetupMenu(client);
		}
		else if (StrEqual(info, "roundrestart"))
		{
			ServerCommand("sm_navbot_tool_force_round_restart");
			ShowSetupMenu(client);
		}
		else if (StrEqual(info, "showtriggers"))
		{
			ServerCommand("showtriggers_toggle");
			ShowSetupMenu(client);
		}
		else if (StrEqual(info, "reloadcfg"))
		{
			ShowReloadCfgConfirm(client);
		}
		else if (StrEqual(info, "unload"))
		{
			ShowUnloadConfirm(client);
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

void ShowUnloadConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_UnloadConfirm);
	menu.SetTitle("Unload plugin?");
	menu.AddItem("yes", "Yes, unload it");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_UnloadConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm plugins unload sm_navbot_mesh_editor");
		}
		else
		{
			ShowSetupMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowReloadCfgConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_ReloadCfgConfirm);
	menu.SetTitle("Reload map to pick up .cfg changes? Any unsaved nav mesh changes will be lost.");
	menu.AddItem("yes", "Yes, reload");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_ReloadCfgConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			char map[64];
			GetCurrentMap(map, sizeof(map));
			ServerCommand("changelevel %s", map);
		}
		else
		{
			ShowSetupMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}


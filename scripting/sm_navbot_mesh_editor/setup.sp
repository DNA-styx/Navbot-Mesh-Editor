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


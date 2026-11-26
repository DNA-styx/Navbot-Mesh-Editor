/**
 * Off-Mesh Links: create/remove/purge special connections between nav areas.
 * Requires Normal edit mode (not Place Painting) -- confirmed from source.
 */

enum struct OffMeshLinkType
{
	int id;
	char name[32];
}

void GetOffMeshLinkTypes(OffMeshLinkType types[12])
{
	types[0].id = 1; strcopy(types[0].name, 32, "Ground");
	types[1].id = 2; strcopy(types[1].name, 32, "Teleport");
	types[2].id = 3; strcopy(types[2].name, 32, "Blast Jump");
	types[3].id = 4; strcopy(types[3].name, 32, "Double Jump");
	types[4].id = 5; strcopy(types[4].name, 32, "Jump Over Gap");
	types[5].id = 6; strcopy(types[5].name, 32, "Climb Up");
	types[6].id = 7; strcopy(types[6].name, 32, "Drop From Ledge");
	types[7].id = 8; strcopy(types[7].name, 32, "Grappling Hook");
	types[8].id = 9; strcopy(types[8].name, 32, "Catapult");
	types[9].id = 10; strcopy(types[9].name, 32, "Strafe Jump");
	types[10].id = 11; strcopy(types[10].name, 32, "Push Ladder");
	types[11].id = 12; strcopy(types[11].name, 32, "Cheat Teleport");
}

char g_PendingOffMeshAction[16];

void ShowOffMeshMenu(int client)
{
	if (g_ClientSection[client] != SECTION_OFFMESH)
	{
		ServerCommand("sm_nav_set_place_mode 0");
		g_ClientSection[client] = SECTION_OFFMESH;
	}

	Menu menu = new Menu(MenuHandler_OffMesh);
	menu.SetTitle("Off-Mesh Links");
	menu.AddItem("create", "Create Link");
	menu.AddItem("remove", "Remove Link");
	menu.AddItem("purge", "Purge Area");
	menu.AddItem("warp", "Warp To Origin");
	menu.AddItem("autoteleports", "Auto Create Teleports");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMesh(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "create")) { ShowOffMeshCreateMenu(client); }
		else if (StrEqual(info, "remove")) { ShowOffMeshRemoveMenu(client); }
		else if (StrEqual(info, "purge")) { ShowOffMeshPurgeMenu(client); }
		else if (StrEqual(info, "warp"))
		{
			ServerCommand("sm_nav_offmesh_warp_to_origin");
			ShowOffMeshMenu(client);
		}
		else if (StrEqual(info, "autoteleports")) { ShowOffMeshAutoTeleportsConfirm(client); }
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

void ShowOffMeshCreateMenu(int client)
{
	Menu menu = new Menu(MenuHandler_OffMeshCreate);
	menu.SetTitle("Create Link -- mark start, set origin, then stand in and aim at the destination before connecting");
	menu.AddItem("mark", "Aim at Start Area Mesh");
	menu.AddItem("origin", "Stand in Origin to set");
	menu.AddItem("connect", "Stand in Destination to set");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMeshCreate(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "mark"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ShowOffMeshCreateMenu(client);
		}
		else if (StrEqual(info, "origin"))
		{
			ServerCommand("sm_nav_offmesh_set_origin");
			ShowOffMeshCreateMenu(client);
		}
		else if (StrEqual(info, "connect"))
		{
			strcopy(g_PendingOffMeshAction, sizeof(g_PendingOffMeshAction), "connect");
			ShowOffMeshTypeMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowOffMeshMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowOffMeshRemoveMenu(int client)
{
	Menu menu = new Menu(MenuHandler_OffMeshRemove);
	menu.SetTitle("Remove Link -- mark start, then disconnect while aiming at the destination");
	menu.AddItem("mark", "Aim at Start Area Mesh");
	menu.AddItem("disconnect", "Aim at Destination to disconnect");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMeshRemove(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "mark"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ShowOffMeshRemoveMenu(client);
		}
		else if (StrEqual(info, "disconnect"))
		{
			strcopy(g_PendingOffMeshAction, sizeof(g_PendingOffMeshAction), "disconnect");
			ShowOffMeshTypeMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowOffMeshMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowOffMeshTypeMenu(int client)
{
	OffMeshLinkType types[12];
	GetOffMeshLinkTypes(types);

	Menu menu = new Menu(MenuHandler_OffMeshType);
	menu.SetTitle("Link Type");

	char idStr[8];
	for (int i = 0; i < sizeof(types); i++)
	{
		IntToString(types[i].id, idStr, sizeof(idStr));
		menu.AddItem(idStr, types[i].name);
	}

	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMeshType(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(g_PendingOffMeshAction, "connect"))
		{
			ServerCommand("sm_nav_offmesh_connect %s", info);
			ShowOffMeshCreateMenu(client);
		}
		else
		{
			ServerCommand("sm_nav_offmesh_disconnect %s", info);
			ShowOffMeshRemoveMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack)
		{
			if (StrEqual(g_PendingOffMeshAction, "connect")) { ShowOffMeshCreateMenu(client); }
			else { ShowOffMeshRemoveMenu(client); }
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowOffMeshPurgeMenu(int client)
{
	Menu menu = new Menu(MenuHandler_OffMeshPurge);
	menu.SetTitle("Purge Area -- select the area, then purge to remove all its links");
	menu.AddItem("select", "Aim at Area Mesh");
	menu.AddItem("purge", "Purge");
	menu.ExitBackButton = true;
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMeshPurge(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "select"))
		{
			ServerCommand("sm_nav_unmark");
			ServerCommand("sm_nav_mark");
			ShowOffMeshPurgeMenu(client);
		}
		else if (StrEqual(info, "purge"))
		{
			ServerCommand("sm_nav_offmesh_purge");
			ServerCommand("sm_nav_unmark");
			ShowOffMeshMenu(client);
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (position == MenuCancel_ExitBack) { ShowOffMeshMenu(client); }
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}

void ShowOffMeshAutoTeleportsConfirm(int client)
{
	Menu menu = new Menu(MenuHandler_OffMeshAutoTeleportsConfirm);
	menu.SetTitle("Auto-create links on every trigger_teleport on this map?");
	menu.AddItem("yes", "Yes, create them");
	menu.AddItem("no", "No, go back");
	menu.ExitButton = false;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_OffMeshAutoTeleportsConfirm(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[8];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "yes"))
		{
			ServerCommand("sm_nav_auto_create_teleports");
		}

		ShowOffMeshMenu(client);
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}


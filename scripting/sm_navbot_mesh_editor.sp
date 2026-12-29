/**
 * NavBot Mesh Editor -- Prerequisites, Elevators, Volumes. Entry point and Server Setup here;
 * each feature has its own file under sm_navbot_mesh_editor/.
 */

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <adminmenu>
#undef REQUIRE_EXTENSIONS
#undef REQUIRE_PLUGIN
#include <navbot>

#define PLUGIN_VERSION "0.72.4"

public Plugin myinfo =
{
	name = "NavBot Mesh Editor",
	author = "Claude.ai guided by DNA.styx",
	description = "Menu-driven nav mesh editing: prerequisites, elevators, volumes",
	version = PLUGIN_VERSION,
	url = "https://github.com/DNA-styx/Navbot-Mesh-Editor"
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	if (late)
	{
		if (!LibraryExists("navbot"))
		{
			strcopy(error, err_max, "NavBot extension not running!");
			return APLRes_SilentFailure;
		}
	}

	return APLRes_Success;
}

ConVar g_hCvarSvCheats;
ConVar g_hCvarNavEdit;
ConVar g_hCvarPrereqEdit;
ConVar g_hCvarElevatorEdit;
ConVar g_hCvarVolumeEdit;
TopMenu g_hAdminMenu = null;

#include "sm_navbot_mesh_editor/common.sp"
#include "sm_navbot_mesh_editor/prerequisites.sp"
#include "sm_navbot_mesh_editor/elevators.sp"
#include "sm_navbot_mesh_editor/volumes.sp"
#include "sm_navbot_mesh_editor/places.sp"
#include "sm_navbot_mesh_editor/offmeshlinks.sp"
#include "sm_navbot_mesh_editor/degenerate.sp"
#include "sm_navbot_mesh_editor/setup.sp"
#include "sm_navbot_mesh_editor/teleporters.sp"
#include "sm_navbot_mesh_editor/stuckbots.sp"

public void OnPluginStart()
{
	RegAdminCmd("sm_navbot_mesh_editor", Cmd_OpenMenu, ADMFLAG_ROOT, "Opens the NavBot mesh editor menu.");

	g_hCvarSvCheats = FindConVar("sv_cheats");
	g_hCvarNavEdit = FindConVar("sm_nav_edit");
	g_hCvarPrereqEdit = FindConVar("sm_nav_prerequisite_edit");
	g_hCvarElevatorEdit = FindConVar("sm_nav_elevator_edit");
	g_hCvarVolumeEdit = FindConVar("sm_nav_volume_edit");

	g_PrereqCache = new ArrayList(sizeof(PrereqCacheEntry));
	Stuck_OnPluginStart();

	if (LibraryExists("adminmenu"))
	{
		Handle adminTopMenu = GetAdminTopMenu();

		if (adminTopMenu != null)
		{
			OnAdminMenuReady(adminTopMenu);
		}
	}
}

public void OnMapStart()
{
	Stuck_OnMapStart();
}

public void OnMapEnd()
{
	Stuck_OnMapEnd();
}

public void OnPluginEnd()
{
	KillStuckSprites();
}

public void OnClientPutInServer(int client)
{
	if (IsFakeClient(client)) { return; }
	if (!CheckCommandAccess(client, "sm_navbot_mesh_editor", ADMFLAG_ROOT)) { return; }

	CreateTimer(3.0, Timer_AutoShowMenu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_AutoShowMenu(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);
	if (client != 0 && IsClientInGame(client)) { ShowTopMenu(client); }
	return Plugin_Stop;
}

// Engine clears all selection state on load
public void OnNavBotNavMeshLoaded()
{
	g_bMarked = false;
	g_ActiveCacheIndex = -1;
	g_BlockerSelected = false;
	g_ElevatorSelected = false;
	g_PlaceModeOn = false;
	g_PlacePaintingOn = false;
	Degen_OnMeshLoaded();

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client)) { continue; }

		int section = g_ClientSection[client];
		g_ClientSection[client] = SECTION_NONE;

		if (section == SECTION_NONE) { continue; }

		switch (section)
		{
			case SECTION_PREREQ: ShowPrereqMenu(client);
			case SECTION_ELEVATOR: ShowElevatorMenu(client);
			case SECTION_VOLUME: ShowBlockerMenu(client);
			case SECTION_PLACES: ShowPlacesMenu(client);
			case SECTION_OFFMESH: ShowOffMeshMenu(client);
			case SECTION_DEGEN: ShowDegenMenu(client);
			case SECTION_TELEPORT: ShowUnmeshedTeleMenu(client, g_TeleFromOffMesh[client]);
		}
	}
}

public void OnAdminMenuReady(Handle topmenu)
{
	TopMenu topMenu = TopMenu.FromHandle(topmenu);

	if (topMenu == g_hAdminMenu)
	{
		return;
	}

	g_hAdminMenu = topMenu;

	TopMenuObject serverCommands = g_hAdminMenu.FindCategory("ServerCommands");

	if (serverCommands != INVALID_TOPMENUOBJECT)
	{
		g_hAdminMenu.AddItem("sm_navbot_mesh_editor", AdminMenu_MeshEditor, serverCommands, "sm_navbot_mesh_editor", ADMFLAG_ROOT);
	}
}

public void AdminMenu_MeshEditor(TopMenu topmenu, TopMenuAction action, TopMenuObject topobj_id, int param, char[] buffer, int maxlength)
{
	if (action == TopMenuAction_DisplayOption)
	{
		Format(buffer, maxlength, "NavBot Mesh Editor");
	}
	else if (action == TopMenuAction_SelectOption)
	{
		ShowTopMenu(param);
	}
}

public Action Cmd_OpenMenu(int client, int args)
{
	if (client == 0)
	{
		ReplyToCommand(client, "Must be run in-game.");
		return Plugin_Handled;
	}

	ShowTopMenu(client);
	return Plugin_Handled;
}

void ShowTopMenu(int client)
{
	if (g_ClientSection[client] == SECTION_PLACES)
	{
		ServerCommand("sm_nav_set_place_mode 0");
		g_PlaceModeOn = false;
	}

	g_ClientSection[client] = SECTION_NONE;

	Menu menu = new Menu(MenuHandler_Top);
	menu.SetTitle("NavBot Mesh Editor v%s", PLUGIN_VERSION);

	char label[64];

	int teleCount = GetUnmeshedTeleCount();
	if (teleCount > 0)
	{
		Format(label, sizeof(label), "Unmeshed Teleporters (%d)", teleCount);
		menu.AddItem("teleports", label);
	}

	ScanDegenLogs();
	if (g_DegenList.Length > 0)
	{
		Format(label, sizeof(label), "Degenerate Areas (%d)", g_DegenList.Length);
		menu.AddItem("degen", label);
	}

	int stuckMaps = GetStuckMapCount();
	if (stuckMaps > 0)
	{
		Format(label, sizeof(label), "Stuck Bot Events (%d maps)", stuckMaps);
		menu.AddItem("stuck", label);
	}

	menu.AddItem("setup", "Server Setup");
	menu.AddItem("prereq", "Prerequisites");
	menu.AddItem("elevator", "Elevators");
	menu.AddItem("volume", "Volumes");
	menu.AddItem("places", "Places");
	menu.AddItem("offmesh", "Off-Mesh Links");
	menu.ExitButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_Top(Menu menu, MenuAction action, int client, int position)
{
	if (action == MenuAction_Select)
	{
		char info[16];
		menu.GetItem(position, info, sizeof(info));

		if (StrEqual(info, "setup"))
		{
			ShowSetupMenu(client);
		}
		else if (StrEqual(info, "prereq"))
		{
			ShowPrereqMenu(client);
		}
		else if (StrEqual(info, "elevator"))
		{
			ShowElevatorMenu(client);
		}
		else if (StrEqual(info, "volume"))
		{
			ShowBlockerMenu(client);
		}
		else if (StrEqual(info, "places"))
		{
			ShowPlacesMenu(client);
		}
		else if (StrEqual(info, "offmesh"))
		{
			ShowOffMeshMenu(client);
		}
		else if (StrEqual(info, "degen"))
		{
			ShowDegenMenu(client);
		}
		else if (StrEqual(info, "teleports"))
		{
			ShowUnmeshedTeleMenu(client, false);
		}
		else if (StrEqual(info, "stuck"))
		{
			ShowStuckMapListMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}



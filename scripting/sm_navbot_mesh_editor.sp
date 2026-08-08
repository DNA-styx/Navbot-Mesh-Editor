/**
 * NavBot Mesh Editor
 * Menu-driven nav mesh editing for NavBot: Prerequisites, Elevators, Volumes.
 * Entry point, admin menu integration, and Server Setup toggles live here;
 * each feature has its own file under sm_navbot_mesh_editor/.
 */

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <adminmenu>
#include <navbot>

#define PLUGIN_VERSION "0.34.0"

public Plugin myinfo =
{
	name = "NavBot Mesh Editor",
	author = "Claude.ai guided by DNA.styx",
	description = "Menu-driven nav mesh editing: prerequisites, elevators, volumes",
	version = PLUGIN_VERSION,
	url = "https://github.com/DNA-styx/Navbot-Mesh-Editor"
};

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
#include "sm_navbot_mesh_editor/setup.sp"

public void OnPluginStart()
{
	RegAdminCmd("sm_navbot_mesh_editor", Cmd_OpenMenu, ADMFLAG_ROOT, "Opens the NavBot mesh editor menu.");

	g_hCvarSvCheats = FindConVar("sv_cheats");
	g_hCvarNavEdit = FindConVar("sm_nav_edit");
	g_hCvarPrereqEdit = FindConVar("sm_nav_prerequisite_edit");
	g_hCvarElevatorEdit = FindConVar("sm_nav_elevator_edit");
	g_hCvarVolumeEdit = FindConVar("sm_nav_volume_edit");

	g_PrereqCache = new ArrayList(sizeof(PrereqCacheEntry));

	if (LibraryExists("adminmenu"))
	{
		Handle adminTopMenu = GetAdminTopMenu();

		if (adminTopMenu != null)
		{
			OnAdminMenuReady(adminTopMenu);
		}
	}
}

// NavBot clears selection state (prereq/volume/elevator) at the start of every mesh load, before
// even reading the file (CNavMesh::Load -> Reset -> DestroyNavigationMesh). So by the time this
// fires, nothing is selected in the engine -- syncing our tracking here is exact, not a guess.
public void OnNavBotNavMeshLoaded()
{
	g_bMarked = false;
	g_ActiveCacheIndex = -1;
	g_BlockerSelected = false;
	g_ElevatorSelected = false;

	if (g_PrereqMenuClient > 0 && IsClientInGame(g_PrereqMenuClient))
	{
		ShowPrereqMenu(g_PrereqMenuClient);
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
	Menu menu = new Menu(MenuHandler_Top);
	menu.SetTitle("NavBot Mesh Editor v%s", PLUGIN_VERSION);
	menu.AddItem("setup", "Server Setup");
	menu.AddItem("prereq", "Prerequisites");
	menu.AddItem("elevator", "Elevators");
	menu.AddItem("blocker", "Volumes");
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
		else if (StrEqual(info, "blocker"))
		{
			ShowBlockerMenu(client);
		}
	}
	else if (action == MenuAction_End)
	{
		delete menu;
	}

	return 0;
}



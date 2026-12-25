/**
 * Shared constants and helpers used by Prerequisites, Elevators, and Volumes.
 */

#define SIZE_STEP 10.0

// Which feature section a client currently has open, if any.
#define SECTION_NONE 0
#define SECTION_PREREQ 1
#define SECTION_ELEVATOR 2
#define SECTION_VOLUME 3
#define SECTION_PLACES 4
#define SECTION_OFFMESH 5
#define SECTION_DEGEN 6
#define SECTION_TELEPORT 7
int g_ClientSection[MAXPLAYERS + 1];

// Confirmed via sm_nav_scripting_list_conditions.
#define TC_EXISTS 1
#define TC_ALIVE 2
#define TC_ENABLED 3
#define TC_LOCKED 4
#define TC_TEAM 5
#define TC_TOGGLE_STATE 6
#define TC_VISIBLE 8
#define TC_PROPDOOR_STATE 11
#define TC_DOOR_OPEN 12

// Common clip/blocker classnames, not tied to one game.
static const char g_CommonIgnoredClassnames[][] = { "func_clip", "func_playerclip" };

// ZPS: confirmed func_humanclip via live testing.
static const char g_ZPSIgnoredClassnames[][] = { "func_humanclip" };

bool IsIgnoredClassname(const char[] classname)
{
	for (int i = 0; i < sizeof(g_CommonIgnoredClassnames); i++)
	{
		if (StrEqual(classname, g_CommonIgnoredClassnames[i], false)) { return true; }
	}

	char folder[32];
	GetGameFolderName(folder, sizeof(folder));

	if (StrEqual(folder, "zps", false))
	{
		for (int i = 0; i < sizeof(g_ZPSIgnoredClassnames); i++)
		{
			if (StrEqual(classname, g_ZPSIgnoredClassnames[i], false)) { return true; }
		}
	}

	return false;
}

public bool TraceFilter_EntityOnly(int entity, int contentsMask, any data)
{
	if (entity == 0 || entity == data) { return false; }

	char classname[64];
	GetEntityClassname(entity, classname, sizeof(classname));

	return !IsIgnoredClassname(classname);
}

// Entities rejected with "Select Next", skipped on the next trace.
#define TRACE_SKIP_MAX 8
int g_TraceSkip[TRACE_SKIP_MAX];
int g_TraceSkipCount = 0;

bool IsTraceSkipped(int entity)
{
	for (int i = 0; i < g_TraceSkipCount; i++)
	{
		if (g_TraceSkip[i] == entity) { return true; }
	}

	return false;
}

public bool TraceFilter_Skip(int entity, int contentsMask, any data)
{
	if (!TraceFilter_EntityOnly(entity, contentsMask, data)) { return false; }

	return !IsTraceSkipped(entity);
}

// Returns the entity under the crosshair, ignoring skipped entities. -1 if none.
int TraceEntityUnderCrosshair(int client)
{
	float eyePos[3], eyeAng[3];
	GetClientEyePosition(client, eyePos);
	GetClientEyeAngles(client, eyeAng);

	TR_TraceRayFilter(eyePos, eyeAng, MASK_ALL, RayType_Infinite, TraceFilter_Skip, client);

	if (TR_DidHit())
	{
		int hit = TR_GetEntityIndex();
		if (hit > 0) { return hit; }
	}

	return -1;
}

// Only ZPS confirmed so far.
bool IsTeamMenuSupported()
{
	char folder[32];
	GetGameFolderName(folder, sizeof(folder));
	return StrEqual(folder, "zps", false);
}

// Checks support and replies with the reason if not. Returns false if the caller should bail.
bool CheckTeamMenuSupported(int client)
{
	if (IsTeamMenuSupported()) { return true; }

	char folder[32];
	GetGameFolderName(folder, sizeof(folder));
	ReplyToCommand(client, "Team menu not configured for game folder \"%s\".", folder);
	return false;
}

// ZPS: 2=Survivors, 3=Zombies, -2=Any.
void GetTeamDisplayName(int teamIndex, char[] buffer, int maxlen)
{
	switch (teamIndex)
	{
		case 2: strcopy(buffer, maxlen, "Survivors");
		case 3: strcopy(buffer, maxlen, "Zombies");
		case -2: strcopy(buffer, maxlen, "Any");
		default: strcopy(buffer, maxlen, "Unknown");
	}
}

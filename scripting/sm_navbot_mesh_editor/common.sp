/**
 * Shared constants and helpers used by Prerequisites, Elevators, and Volumes.
 */

#define SIZE_STEP 10.0

// Confirmed via sm_nav_scripting_list_conditions. Shared by Prerequisite and Volume toggles.
#define TC_EXISTS 1
#define TC_ALIVE 2
#define TC_ENABLED 3
#define TC_LOCKED 4
#define TC_TEAM 5
#define TC_TOGGLE_STATE 6
#define TC_VISIBLE 8

public bool TraceFilter_EntityOnly(int entity, int contentsMask, any data)
{
	return entity != 0 && entity != data;
}

// Team support per game. Only ZPS confirmed so far.
bool IsTeamMenuSupported()
{
	char folder[32];
	GetGameFolderName(folder, sizeof(folder));
	return StrEqual(folder, "zps", false);
}

// Display name for a team index, per game. ZPS: 2=Survivors, 3=Zombies, -2=Any.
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

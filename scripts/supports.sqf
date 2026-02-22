#include "\AC\defines\commonDefines.inc"

// Handling fire support

/*
	Struktura supportu:
	Support má vlastní modul, který zaregistruješ k battalionu
	Support má vlastní strukturu v rámci battalionu

	Struktura:
		Side - ke kterýmu je to battalionu
		Type
		Ammo type
		nRounds
		Cost
		Timeout
*/

// Register supports in modules.
ACF_registerSupports = {
	params ["_battalion","_type"];
	private _side = GVAR(_battalion,"side");

	private _data = [];
	private _supports = [];
	if (_type != "Custom") then {
		_supports = getArray (configfile >> "AC" >> "Battalions" >> _type >> "Supports");

		// Data structure
		{
			private _cfg = configfile >> "AC" >> "Supports" >> _x;
			_data pushBack [
				getText 	(_cfg >> "name"), 			// 0
				getText 	(_cfg >> "tooltip"),		// 1
				getNumber 	(_cfg >> "cost"),			// 2
				getNumber 	(_cfg >> "timeout") + time,	// 3
				getNumber 	(_cfg >> "timeout"),		// 4
				getNumber 	(_cfg >> "type"),			// 5
				getText 	(_cfg >> "ammo"),			// 6
				getNumber 	(_cfg >> "nRounds"),		// 7
				getNumber 	(_cfg >> "radius"),			// 8
				{true}									// 9
			];
		} forEach _supports;
	};

	{
		if ([GVAR(_x,"side")] call AC_fnc_numberToSide == _side) then {
			private _condition = GVAR(_x,"condition");
			if(_condition == "") then {_condition = "true"};
			_data pushBack [
				GVAR(_x,"name"), 			// 0
				GVAR(_x,"tooltip"), 		// 1
				GVAR(_x,"cost"),			// 2
				GVAR(_x,"timeout") + time,	// 3
				GVAR(_x,"timeout"),			// 4
				SUPPORT_ARTY,				// 5
				GVAR(_x,"ammo"),			// 6
				GVAR(_x,"nRounds"),			// 7
				GVAR(_x,"radius"),			// 8
				compileFinal _condition		// 9
			];
		};
	} forEach (entities "AC_ModuleArtillerySupport");

	{
		if ([GVAR(_x,"side")] call AC_fnc_numberToSide == _side) then {
			private _condition = GVAR(_x,"condition");
			if(_condition == "") then {_condition = "true"};
			_data pushBack [
				GVAR(_x,"name"), 			// 0
				GVAR(_x,"tooltip"), 		// 1
				GVAR(_x,"cost"),			// 2
				GVAR(_x,"timeout") + time,	// 3
				GVAR(_x,"timeout"),			// 4
				SUPPORT_CAS,				// 5
				GVAR(_x,"Aircraft"),		// 6
				GVAR(_x,"SupportMode"),		// 7
				GVAR(_x,"Height"),			// 8
				compileFinal _condition	// 9
			];
		};
	} forEach (entities "AC_ModuleCAS");

	SVARG(_battalion,"ec_supportsList",_data);
};

#define SUPPORTS_ETA 20
// Server function
ACF_callSupport = {
	params ["_pos","_battalion","_index"];
	private _supportData = GVAR(AC_playerBattalion,"ec_supportsList");
	private _data = _supportData#_index;
	_data params ["_name","_tooltip","_cost","_timeout","_defaultTimeout","_type","_support","_nRounds","_radius","_condition"];

	// Remove commander's money, reset timeout
	private _side = GVAR(_battalion,"side");
	private _points = GVAR(_battalion,"points");
	if (_points < _cost) exitWith {};
	SVARG(_battalion,"points", _points - _cost);

	// Restart cooldown
	_data set [3,time + (_data#4)];
	SVARG(AC_playerBattalion,"ec_supportsList",_supportData);
	// Create fire support marker:
	if (_type == SUPPORT_ARTY) then {
		[_pos,_radius, _nRounds * 5 + SUPPORTS_ETA,_index] remoteExec ["ACF_drawSupportArea",_side];
		sleep SUPPORTS_ETA;
		[_pos, _support, _radius, _nRounds, 4, {}, 0, 250, 150, ["shell1","shell2"]] spawn ACF_fireSupport;

	} else {
		[_pos, 115, 3 * SUPPORTS_ETA,_index] remoteExec ["ACF_drawSupportArea",_side];
		sleep SUPPORTS_ETA;
		if (isNil "_radius") then {_radius=600;};
		[[_pos, 25] call ACF_randomPos, _support, _side, _battalion, _nRounds, _radius, _index] spawn ACF_CAS;
	};
};

// Show or hide buy button
ACF_ui_buttonSupportsPressed = {
	// Find out position of the button in the table
	private _battalion = AC_playerBattalion;
	private _index = (ctCurSel UGVAR("ac_supportsList"));

	setMousePosition [0.5,0.5];
	AC_supportMode = true;

	// Wait for clicking or closing map
	waitUntil {AC_supportsPlaced#0 != 0 || {!visibleMap}};
	if (!visibleMap) exitWith{}; // do not fire if map closed!
	((UGVAR("ac_supportsList") ctRowControls _index)#5) ctrlEnable false;
	[AC_supportsPlaced, _battalion, _index] remoteExec ["ACF_callSupport",2];

	AC_supportMode = false;
	AC_supportsPlaced = [0,0,0];

	// Wait for UI update
	[] spawn {
		private _points = GVAR(AC_playerBattalion,"points");
		waitUntil {GVAR(AC_playerBattalion,"points") != _points};
		call ACF_ui_updateCommandUI;
	};
};

ACF_getSupportRadius = {
	private _index = ctCurSel UGVAR("ac_supportsList");
	private _data = GVAR(AC_playerBattalion,"ec_supportsList");
	private _radius = _data#_index#8;
	if (_data#_index#5 == SUPPORT_CAS) then {_radius = 115};
	_radius
};

ACF_drawSupportArea = {
	params ["_pos","_radius","_timeout","_index"];

	private _data = GVAR(AC_playerBattalion,"ec_supportsList");
	private _typeData = _data#_index;
	private _name = _typeData#0;

	//draw marker
	private _mrk = createMarkerLocal [str _pos,_pos];
	_mrk setMarkerShapeLocal "ELLIPSE";
	_mrk setMarkerSizeLocal [_radius,_radius];
	_mrk setMarkerAlphaLocal 0.5;

	private _mrk2 = createMarkerLocal [str (_pos + [0]),_pos];
	_mrk2 setMarkerShapeLocal "ICON";
	_mrk2 setMarkerTypeLocal "hd_destroy";
	_mrk2 setMarkerTextLocal _name;

	sleep (_timeout + 5);
	deleteMarkerLocal _mrk;
	deleteMarkerLocal _mrk2;
};

// HEAVILY modified BIS_fnc_moduleCAS from Karel Moricky
ACF_cas = {
	params ["_pos","_aircraft","_side","_caller","_weaponTypesID",["_height",600],"_index"];
	private _dir = _caller getDir _pos;
	//fly from nearby base or battalion location
	private _basesToSpawn = [_side] call ACF_findSpawnBases;
	_basesToSpawn = [_basesToSpawn,[],{_x distance _pos},"ASCEND"] call BIS_fnc_sortBy;
	if (count _basesToSpawn > 0) then {
		{
			if ( _x distance _pos > 850 && _x distance _caller < _pos distance _caller) exitwith { _caller = _x};
		} foreach _basesToSpawn;
	};

	//handle support index
	private _data = GVAR(AC_playerBattalion,"ec_supportsList");
	private _typeData = _data#_index;


	//--- Detect guns
	_weaponTypes = switch _weaponTypesID do {
		case 0: {["machinegun","cannon","vehicleweapon","vn_mgun_base","vn_autocannon_base","lib_planemgun_base","lib_planecannon_base","mgun","autocannon_base_f"]};
		case 1: {["missilelauncher","rocketpods","vn_rocketpod_base"]};
		case 2: {["machinegun","missilelauncher","rocketpods","vn_rocketpod_base","cannon","vehicleweapon","vn_mgun_base","vn_autocannon_base","lib_planemgun_base","lib_planecannon_base","mgun","autocannon_base_f"]};
		case 3: {["bomblauncher","vn_bomblauncher","weapon_lgblauncherbase","lib_bomb_mount_base"]};
		default {[]};
	};
	_weapons = [];
	{
		_weaponType = tolower ((_x call bis_fnc_itemType) select 1);
		if (_weaponType in _weaponTypes) then {
			_modes = getarray (configfile >> "cfgweapons" >> _x >> "modes");
			_mode = _modes select 0;
			if (_mode == "this") then {_mode = _x;};
			if (count _modes > 0) then {
				_ff = !(_weaponType in ["bomblauncher","vn_bomblauncher","weapon_lgblauncherbase","lib_bomb_mount_base","missilelauncher","rocketpods","vn_rocketpod_base"]);
				_weapons set [count _weapons,[_x,_mode,_ff]];
			};
		};
	} foreach (_aircraft call bis_fnc_weaponsEntityType);

	//--- Create plane
	private _planePos = [getPosASL _caller,-850,_dir] call bis_fnc_relpos;
	_adjust = _height + (getTerrainHeightASL getPosWorld _caller max getTerrainHeightASL _pos);
	private _speed = 80;
	_planePos set [2,_adjust];
	_dir = _planePos getDir _pos;
	private _planeArray = [_planePos,_dir,_aircraft,_side] call bis_fnc_spawnVehicle;
	private _plane = _planeArray#0;
	_pos set [2,0]; //This makes the bombs hit... for RHS anyway
	_plane move _pos;
	_plane limitSpeed 125;
	_plane flyInHeightASL [_height, 40, (_height * 2)];
	_plane flyInHeight _height;
	_plane disableai "target";
	_plane disableai "autotarget";
	_plane setcombatmode "blue";
	private _planegroup = group _plane;
	private _distance = 750;
	switch (_weaponTypesID) do {
		case 0: {_adjust = 0.17;};
		case 1: {_adjust = 0.28;};
		case 2: {_adjust = 0.23;};
		case 3: {
			_adjust = 0.225;
			_distance = 550;
		};
		default {_adjust = 0.22;};
	};
	_distance = _distance + ((_height-100)*0.25);
	_plane setVelocity [
		(sin _dir * _speed),
		(cos _dir * _speed),
		0
	];

	//--- Approach
	private _fire = [] spawn {waituntil {false}};
	_fireNull = true;
	private _time = 3 + ((_height-100)*0.0025);
	private _pilot = driver _plane;
	waituntil {
		//--- Fire!
		if ( (getposasl _plane) distance2d _pos < _distance && _fireNull) then {
			_plane flyInHeight 35;
			_plane enableai "target";
			_plane enableai "autotarget";
			_plane setBehaviour "COMBAT";
			//--- Use targeting laser
			private _targetType = if (_side getfriend west > 0.6) then {"LaserTargetW"} else {"LaserTargetE"};
			private _target = ((_pos nearEntities [_targetType,100])) param [0,objnull];

			if (isnull _target) then {
				//use known enemy if no laser marker
				_target = _pilot findNearestEnemy _pos;
				//use fake laser marker if no known enemy or enemy
				if (isnull _target || _target distance _pos > 100) then {
					_target = createvehicle [_targetType,_pos,[],1,"none"];
				};
			};

			//_pilot dowatch _target;
			//_plane move getPosASL _target;
			//_pilot lookAt _target;
			_pilot dotarget _target;

			private _actionTime = time + _time;
			waituntil {
				sleep 0.1;
				time > (_actionTime)  || {_weaponTypesID == 3} || {_adjust < _plane aimedAtTarget [_target]} || {!(alive _plane)} // align to target
			};
			_plane move _pos;

			_fireNull = false;
			terminate _fire;
			_actionTime = time + 3;
			_fire = [_plane,_weapons,_target,_weaponTypesID,_pilot,_actionTime,_adjust] spawn {
				_plane = _this select 0;
				_weapons = _this select 1;
				_target = _this select 2;
				_weaponTypesID = _this select 3;
				_pilot = _this select 4;
				_actionTime = _this select 5;
				_adjust = _this select 6;
				_fired = false;
				waituntil {
					sleep 0.1;
        			//_pilot dotarget _target;
					{
						if ( (_x select 2) || {_adjust < _plane aimedAtTarget [_target,(_x select 0)]} || {time > _actionTime } ) then {
							_fired = _plane fireattarget [_target,(_x select 0)];
							if (!_fired) then {
								_plane selectweapon (_x select 0);
								_weapon = [_x select 0,_x select 1];
								_pilot forceweaponfire _weapon;
								_fired = true;
							};
						};
					} foreach _weapons;
					time > _actionTime || (_weaponTypesID == 3 && _fired) || {!(alive _plane)} //--- Shoot only for specific period or only one bomb
				};
				sleep 0.1;
			};
		};
		scriptdone _fire || isnull _plane
	};
	if !(alive _plane) exitWith {
		// Extend cooldown
		_typeData set [3,time + ((_typeData#4)*2)];
		SVARG(AC_playerBattalion,"ec_supportsList",_data);
		private _otherSides = [WEST, EAST, RESISTANCE] - [_side];
		SEND_NOTIFICATION(NN_SUPPORT_KILLED,"Friendly",_side);
		SEND_NOTIFICATION(NN_SUPPORT_KILLED,"Enemy",_otherSides);
	};
	_plane limitSpeed 1000;
	_plane move ([_pos,-2000,_dir] call bis_fnc_relpos);
	_pilot setBehaviour "STEALTH";

	sleep 35;
	// Delete plane
	if (alive _plane) then {
		{_plane deleteVehicleCrew  _x} foreach (crew _plane);
	    _planegroup deleteGroupWhenEmpty true;
		if !(local _planegroup) then {
		    [_planegroup, true] remoteExec ["deleteGroupWhenEmpty", groupOwner _planegroup];
		};
		deletevehicle _plane;
	} else {
		// Extend cooldown
		_typeData set [3,time + ((_typeData#4)*2)];
		SVARG(AC_playerBattalion,"ec_supportsList",_data);
		private _otherSides = [WEST, EAST, RESISTANCE] - [_side];
		SEND_NOTIFICATION(NN_SUPPORT_KILLED,"Friendly",_side);
		SEND_NOTIFICATION(NN_SUPPORT_KILLED,"Enemy",_otherSides);
	};
};


ACF_fireSupport = {
	/*
	Author: Vaclav "Watty Watts" Oliva

	Description:
	Virtual fire support of artillery/mortar unit.

	Parameters:
	Select 0 - ARRAY or OBJECT or STRING: Target position ([x,y,z] or Object or "Marker")
	Select 1 - STRING: Ammo (you can use nil or empty string for default 82mm mortar)
	Select 2 - NUMBER: Radius
	Select 3 - NUMBER: Number of rounds to be fired
	Select 4 - NUMBER or ARRAY: Delay between rounds - use either #x for precise timing or [#x,#y] for setting min and max delay
	Select 5 - (OPTIONAL) CODE: Condition to end bombardment before all rounds are fired
	Select 6 - (OPTIONAL) NUMBER: Safezone radius - minimal distance from the target position where shells may be fired at
	Select 7 - (OPTIONAL) NUMBER: Altitude where the shell will be created, default 250
	Select 8 - (OPTIONAL) NUMBER: Descending velocity, in m/s. Default is 150, if you use flare as ammo, set it to lower value (1-5) to let it fall down slowly
	Select 9 - (OPTIONAL) ARRAY: String of sounds to be played on the incoming shell, default is silence

	Returns:
	Boolean

	Examples:
	_barrage = [BIS_Player,"Sh_82mm_AMOS",100,24,10] spawn BIS_fnc_fireSupportVirtual;
	_barrage = [[3600,3600,0],nil,100,24,10] spawn BIS_fnc_fireSupportVirtual;
	_barrage = ["BIS_mrkTargetArea","",100,24,10,{BIS_Player distance BIS_EscapeZone < 100}] spawn BIS_fnc_fireSupportVirtual;
	_barrage = [BIS_Player,nil,100,24,10,{dayTime > 20},50] spawn BIS_fnc_fireSupportVirtual;
	_barrage = [BIS_Victim,"Sh_82mm_AMOS",100,24,10,{dayTime > 20},75,500,200,["mortar1","mortar2"]] spawn BIS_fnc_fireSupportVirtual;
	_barrage = [
		BIS_Victim,
		"Sh_82mm_AMOS",
		100,
		24,
		[10,20],
		{dayTime > 20},
		75,
		500,
		200,
		["mortar1","mortar2"]
	] spawn BIS_fnc_fireSupportVirtual;
	*/

	// Params
	params
	[
		["_position",objNull,[objNull,[],""]],
		["_ammo","Sh_82mm_AMOS",[""]],
		["_radius",100,[999]],
		["_limit",10,[999]],
		["_delay",10,[999,[]]],
		["_condition",{false},[{}]],
		["_safeZone",0,[999]],
		["_altitude",250,[999]],
		["_velocity",150,[999]],
		["_shellSounds",[""],[[]]]
	];

	// Check for validity
	if ((_position isEqualType "") and {getMarkerType _position == ""}) exitWith {["VIRTUAL ARTILLERY SUPPORT: Non-existent marker %1 for barrage used!",_position] call BIS_fnc_logFormat; false};
	if ((_position isEqualType objNull) and {isNull _position}) exitWith {["VIRTUAL ARTILLERY SUPPORT: Non-existent object %1 for barrage used!",_position] call BIS_fnc_logFormat; false};
	if ((_position isEqualType []) and {count _position != 3}) exitWith {["VIRTUAL ARTILLERY SUPPORT: Wrong coordinates %1 for barrage used!",_position] call BIS_fnc_logFormat; false};
	if (_ammo == "") then {_ammo = "Sh_82mm_AMOS"};
	if (!(isClass (configFile >> "CfgAmmo" >> _ammo))) exitWith {["VIRTUAL ARTILLERY SUPPORT: Non-existing ammo classname %1 for virtual fire support!",_ammo] call BIS_fnc_logFormat; false};
	if (_radius < 0) exitWith {"VIRTUAL ARTILLERY SUPPORT: radius cannot be lower than 0 meters!" call BIS_fnc_log; false};
	if (_limit < 1) exitWith {"VIRTUAL ARTILLERY SUPPORT: At least one round must be fired!" call BIS_fnc_log; false};
	if ((_delay isEqualType 999) and {_delay < 0}) exitWith {"VIRTUAL ARTILLERY SUPPORT: Delay cannot be less than 0 seconds!" call BIS_fnc_log; false};
	if ((_delay isEqualType []) and {count _delay != 2}) exitWith {"VIRTUAL ARTILLERY SUPPORT: Wrong format of random delay, use [#x,#y]." call BIS_fnc_log; false};
	if ((_delay isEqualType []) and {_delay select 0 < 0}) exitWith {"VIRTUAL ARTILLERY SUPPORT: Min delay cannot be less than 0 seconds!" call BIS_fnc_log; false};
	if ((_delay isEqualType []) and {_delay select 1 < 0}) exitWith {"VIRTUAL ARTILLERY SUPPORT: Max delay cannot be less than 0 seconds!" call BIS_fnc_log; false};
	if ((_delay isEqualType []) and {_delay select 1 < _delay select 0}) exitWith {"VIRTUAL ARTILLERY SUPPORT: Max delay cannot be lower than min delay!" call BIS_fnc_log; false};
	if (_safeZone < 0) exitWith {"VIRTUAL ARTILLERY SUPPORT: Safezone cannot be lower than 0!" call BIS_fnc_log; false};
	if (_safeZone > _radius) exitWith {"VIRTUAL ARTILLERY SUPPORT: Safezone cannot be bigger than radius!" call BIS_fnc_logFormat; false};
	if (_altitude < 0) exitWith {"VIRTUAL ARTILLERY SUPPORT: Altitude cannot be lower than 0m!" call BIS_fnc_logFormat; false};

	// Private variables, set roundsFired to 0
	private ["_roundsFired","_targetPos","_finalPos","_marker","_shell","_minDelay","_maxDelay","_finalDelay"];
	_roundsFired = 0;

	// Handle delays
	if (_delay isEqualType 999) then {_minDelay = _delay; _maxDelay = _delay};
	if (_delay isEqualType []) then {_minDelay = _delay select 0; _maxDelay = _delay select 1};

	// Log the action
	// ["VIRTUAL ARTILLERY SUPPORT: target: %1 ammo: %2 limit: %3",_position, _ammo, _limit] call BIS_fnc_logFormat;

	//simulation for bases
	private _simulationZone = (group ((entities "logic") select 0)) createUnit ["LOGIC",_position , [], 0, ""];
	_simulationZone setVariable ["simulationRange", 300];
	AC_battlesInProgress pushBack _simulationZone;

	// Fire support
	while
	{
		(_roundsFired < _limit)
	}
	do
	{
		// if the condition is triggered, stop the barrage
		if (!(isNil _condition) and (_condition)) exitWith {/*["VIRTUAL ARTILLERY SUPPORT: Condition to end bombardment activated."] call BIS_fnc_log*/};

		// Getting the position - done each time to be able to track moving targets
		if (_position isEqualType "") then {_targetPos = getMarkerPos _position};
		if (_position isEqualType objNull) then {_targetPos = getPos _position};
		if (_position isEqualType []) then {_targetPos = _position};

		// Selecting the final position where the AI should fire
		_finalPos = [_targetPos,(random (_radius - _safeZone)) + _safeZone, random 360] call BIS_fnc_relPos;
		_shell = _ammo createVehicle [_finalPos select 0, _finalPos select 1, _altitude];

		_shell setVectorDirAndUp ([[vectordir _shell,vectorup _shell], 0, -90, 0] call BIS_fnc_transformVectorDirAndUp);
        _shell setVelocity [0,0,-(abs _velocity)];

		_roundsFired = _roundsFired + 1;

		if !(_shellSounds isEqualTo [""]) then {[_shell,(selectRandom _shellSounds)] remoteExec ["say3D"]};

		_finalDelay = _minDelay + (random (_maxDelay - _minDelay));
		sleep _finalDelay;
	};

	// if !(_roundsFired < _limit) then {["VIRTUAL ARTILLERY SUPPORT: Fire mission finished, shell limit:%1 reached.",_limit] call BIS_fnc_logFormat};

	//end simulation for bases
	AC_battlesInProgress = AC_battlesInProgress - [_simulationZone];
	deleteVehicle _simulationZone;

	// Return
	true
};
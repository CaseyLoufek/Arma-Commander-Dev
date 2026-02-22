#include "\AC\defines\commonDefines.inc"

// Only base simulation is calculated now
ACF_checkSimulation = {
	//predefine loop variables and get defines to improve effeciency
	private ["_pos", "_deployed","_baseSide","_farUnits","_peri"];
	//private	_spawnR = SPAWN_RANGE;
	//private	_despawnR = DESPAWN_RANGE;
	//private	_dFalse = DEPLOYED_FALSE;
	//private	_dTrue = DEPLOYED_TRUE;

	{
		if (GVARS(_x,"contested",false) == false) then { // No need to check while contested
			_pos = getPosATL _x;
			_baseSide = GVARS(_x,"side",sideUnknown);
			//Contest/discover empty base if in range using simple check
			if ( _baseSide == sideEmpty || _baseSide == sideunknown ) then {
				_peri = GVAR(_x,"out_perimeter");
				_farUnits = _pos nearEntities ["AllVehicles", _peri];
				if ( _farUnits findIf { side _x != civilian } > -1 ) then {
					_x spawn ACF_battleAgent;
					private _sides = ([west, east, independent] - [_baseSide]);
					private _color = "Wdetected";
					private _baseEnc = _x;
					{
						private _detectingSide = _x;
						if ( _farUnits findIf {side _x == _detectingSide} > -1 ) then {

							_color = switch (_x) do {
							    case west: { "Wdetected" };
							    case east: { "Edetected" };
							    case resistance: { "Idetected" };
							};
							if (!GVARS(_baseEnc,_color,true)) then {
								SVARG(_baseEnc,_color,true);
								[_baseEnc] remoteExec ["ACF_ui_revealGroup",_x];
							};

						};
						true
					} count _sides;
				};
			} else {
				//Claimed Bases
				_deployed = GVAR(_x,"deployed");

				//Deploy if enemy near
				if (_deployed == DEPLOYED_FALSE ) then {
					_farUnits = _pos nearEntities ["AllVehicles", SPAWN_RANGE];
					if ( _farUnits findIf { side _x != _baseSide && {side _x != civilian} } > -1 )
					 exitWith {	[_x] spawn AC_gar_deployGarrison; };
				};

				//Undeploy if no enemies
				if (_deployed == DEPLOYED_TRUE) then {
					_farUnits = _pos nearEntities ["AllVehicles", DESPAWN_RANGE];
					if ( _farUnits findIf { side _x != _baseSide && {side _x != civilian} } == -1 )
					 exitWith {	[_x] spawn AC_gar_undeployGarrison;	};
				} else {
					if (_deployed != DEPLOYED_FALSE) then {
						_farUnits = _pos nearEntities ["AllVehicles", SPAWN_RANGE]; //grab smaller nearentities radius if still deploying, only want to do this once
					};
				};

				//Contest/discover base if in range
				_peri = GVAR(_x,"out_perimeter");
				if ( _farUnits findIf { side _x != _baseSide && { _x distance _pos < _peri && {side _x != civilian} } } > -1 ) then {
					_x spawn ACF_battleAgent;
					private _sides = ([west, east, independent] - [_baseSide]);
					private _color = "Wdetected";
					private _baseEnc = _x;
					{
						private _detectingSide = _x;
						if ( _farUnits findIf  { side _x == _detectingSide && { _x distance _pos < _peri } } > -1 ) then {

							_color = switch (_x) do {
							    case west: { "Wdetected" };
							    case east: { "Edetected" };
							    case resistance: { "Idetected" };
							};
							if (!GVARS(_baseEnc,_color,true)) then {
								SVARG(_baseEnc,_color,true);
								[_baseEnc] remoteExec ["ACF_ui_revealGroup",_x];
							};

						};
						true
					} count _sides;
				};

			};
		};
		true
	} count AC_bases;
};


// New new group detection check, may be less sensitive but should mimic other stealth systems and be less intensive.
ACF_groupdetectionCheck = {

	private ["_side", "_enemy", "_ownGroups","_leader","_color"];
	{
		_side = GVAR(_x,"side");
		_enemy = [_side] call ACF_enemySide;
		_color = switch (_enemy) do {
		    case west: { "Wdetected" };
		    case east: { "Edetected" };
		    case resistance: { "Idetected" };
	    	default { "Wdetected"};
		};
		_ownGroups = AC_operationGroups select {side _x == _side};

		{
			//_group = _x;
			_leader = vehicle leader _x;
			if (!GVARS(_x,_color,false)) then {
				if (_enemy knowsAbout _leader > DETECTION_THRESHOLD) exitWith {
					SVARG(_x,_color,true);
					[_x] remoteExec ["ACF_ui_revealGroup",_enemy];
					//systemChat format ["%1 Revealed!", GVAR(_group,"callsign")];
				};
			} else {
				if (_enemy knowsAbout _leader <= DETECTION_THRESHOLD) then {
						SVARG(_x,_color,false);
						//systemChat format ["%1 Forgotten", GVAR(_group,"callsign")];
				};
			};
			true
		} count _ownGroups;
		true
	} count AC_battalions;
};

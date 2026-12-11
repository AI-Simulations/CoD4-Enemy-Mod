#include common_scripts\utility;
#include maps\_utility;

// Survival armories (MW3): weapon, equipment and air support crates at the map's armory spots.
// Walk up, hold Use to open the list; Fire / Aim move through it, Use buys, Melee or walking away closes it.
// The items come from the map data (tools/survival.py): only the level's own weapons can be given.
// Row: "kind|weapon|name|cost|rank", a weapon's class tab after it ("weapon|...|Pistols"), an upgrade's base gun after it
// ("attach|m4_acog_mp|ACOG Scope|1250|29|m4_grunt": MW3's attachments are CoD4's weapon variants, one per gun).

preload()
{
	cfg = level.surv;
	level.surv_level_weapons = [];
	names = strtok( cfg.level_weapons, " " );
	for ( i = 0; i < names.size; i++ )
		level.surv_level_weapons[ names[ i ] ] = true;
	precachemodel( cfg.grenade_model );
	precachestring( &"SCRIPT_PLUS" );
	level.surv_armory_names = strtok( "Weapon Armory,Equipment Armory,Air Support Armory", "," );
	level.surv_armory_titles = strtok( "WEAPON ARMORY,EQUIPMENT ARMORY,AIR SUPPORT ARMORY", "," );
	level.surv_armory_colors = [];
	level.surv_armory_colors[ 0 ] = ( 1, 0.85, 0.3 );
	level.surv_armory_colors[ 1 ] = ( 0.5, 1, 0.5 );
	level.surv_armory_colors[ 2 ] = ( 0.5, 0.75, 1 );
	level.surv_items = [];
	for ( a = 0; a < 3; a++ )
	{
		level.surv_items[ a ] = [];
		rows = cfg.shop[ a ];
		for ( i = 0; i < rows.size; i++ )
		{
			c = strtok( rows[ i ], "|" );
			it = spawnstruct();
			it.kind = c[ 0 ];
			it.weapon = c[ 1 ];
			it.name = c[ 2 ];
			it.cost = int( c[ 3 ] );
			it.rank = int( c[ 4 ] );
			if ( it.kind == "weapon" && c.size > 5 )
				it.tab = c[ 5 ];
			if ( it.kind == "attach" )
				it.base = c[ 5 ];
			if ( it.kind == "attach" )
				precacheitem( it.weapon );
			else if ( it.kind == "weapon" || it.kind == "grenade" || it.kind == "claymore" || it.kind == "c4" )
			{
				precacheitem( it.weapon ); // the MP-map levels load the whole armory; SP wants each weapon precached
				it.icon = logstring( "icon " + it.weapon ); // the d3d9.dll answers with the weapon's HUD icon material
			}
			else if ( it.kind == "ammo" )
				it.icon = "compass_objpoint_ammo";
			else if ( it.kind == "airstrike" )
				it.icon = "compass_objpoint_airstrike";
			if ( it.kind == "attach" ) // an upgrade shows its gun's picture (the MP variants' HUD pictures are not in the level)
				for ( j = 0; j < level.surv_items[ a ].size; j++ )
					if ( level.surv_items[ a ][ j ].weapon == it.base && isdefined( level.surv_items[ a ][ j ].icon ) )
						it.icon = level.surv_items[ a ][ j ].icon;
			if ( isdefined( it.icon ) && it.icon != "" )
				precacheshader( it.icon );
			else
				it.icon = undefined;
			level.surv_items[ a ][ level.surv_items[ a ].size ] = it;
		}
	}
	// the weapon armory's tabs: its weapon classes in table order, then the upgrades of the gun in hand
	level.surv_tabs = [];
	items = level.surv_items[ 0 ];
	for ( i = 0; i < items.size; i++ )
		if ( isdefined( items[ i ].tab ) && ( !level.surv_tabs.size || level.surv_tabs[ level.surv_tabs.size - 1 ] != items[ i ].tab ) )
			level.surv_tabs[ level.surv_tabs.size ] = items[ i ].tab;
	if ( level.surv_tabs.size )
		level.surv_tabs[ level.surv_tabs.size ] = "Upgrades";
}

// the armory gun a weapon is (itself, or the base of an upgrade), or undefined
weapon_base( weapon )
{
	items = level.surv_items[ 0 ];
	for ( i = 0; i < items.size; i++ )
	{
		if ( items[ i ].kind == "weapon" && items[ i ].weapon == weapon )
			return weapon;
		if ( items[ i ].kind == "attach" && items[ i ].weapon == weapon )
			return items[ i ].base;
	}
	return undefined;
}

// the version of an armory gun the player carries (the gun or one of its upgrades), or undefined
owned_version( base )
{
	if ( self hasweapon( base ) )
		return base;
	items = level.surv_items[ 0 ];
	for ( i = 0; i < items.size; i++ )
		if ( items[ i ].kind == "attach" && items[ i ].base == base && self hasweapon( items[ i ].weapon ) )
			return items[ i ].weapon;
	return undefined;
}

// the rows a tab shows: a class's guns, or "Upgrades": the attachments of the gun in hand
tab_items( items, tab )
{
	view = [];
	name = level.surv_tabs[ tab ];
	base = undefined;
	if ( name == "Upgrades" && isdefined( self.surv_menu_weapon ) )
		base = weapon_base( self.surv_menu_weapon );
	for ( i = 0; i < items.size; i++ )
	{
		it = items[ i ];
		if ( name == "Upgrades" )
			ok = it.kind == "attach" && isdefined( base ) && it.base == base;
		else
			ok = isdefined( it.tab ) && it.tab == name;
		if ( ok )
			view[ view.size ] = it;
	}
	return view;
}

// MW3's armory stations from CoD4 multiplayer's headquarters radios: a case with a laptop and its clip brushes (the level
// keeps three sets, "surv_station_clip"), moved here so the case is solid to the player and the AI (disconnectpaths), with
// what the station sells on it: rifles, a claymore and C4, a radio for air support
station( a, pos )
{
	cfg = level.surv;
	yaw = 0;
	if ( isdefined( cfg.station_yaw ) && isdefined( cfg.station_yaw[ a ] ) )
		yaw = cfg.station_yaw[ a ];
	else
		yaw = cfg.armory_yaw[ a ];
	crate = spawn( "script_model", pos );
	crate setmodel( cfg.crate );
	crate.angles = ( 0, yaw, 0 );
	crate.surv_props = [];
	if ( isdefined( cfg.station_base ) && isdefined( cfg.station_base[ a ] ) )
	{
		clips = getentarray( "surv_station_clip", "targetname" );
		for ( i = 0; i < clips.size; i++ )
			if ( clips[ i ].script_noteworthy == "" + a )
			{
				clips[ i ].origin = pos + ( clips[ i ].origin - cfg.station_base[ a ] );
				clips[ i ] disconnectpaths();
			}
		if ( a != 0 )
			crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "com_laptop_2_open", cfg.station_laptop[ a ], cfg.station_laptop_angles[ a ], true );
	}
	top = 30;
	if ( a == 0 )
	{
		crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "weapon_ak47", ( -2, -8, top + 1 ), ( 0, yaw + 90, 90 ), false );
		crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "weapon_m4grunt_sp", ( 2, 8, top + 1 ), ( 0, yaw + 95, 90 ), false );
	}
	else if ( a == 1 )
	{
		crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "weapon_claymore", ( 0, -14, top ), ( 0, yaw, 0 ), false );
		crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "weapon_c4", ( 6, 14, top ), ( 0, yaw + 30, 0 ), false );
	}
	else
		crate.surv_props[ crate.surv_props.size ] = station_prop( crate, "com_transistor_radio", ( 0, 14, top ), ( 0, yaw + 180, 0 ), false );
	return crate;
}

// a model on the station: offset in the case's own axes (or, for the laptop, in the world's as the MP map placed it)
station_prop( crate, model, offset, angles, world )
{
	if ( !world )
	{
		f = anglestoforward( crate.angles );
		r = anglestoright( crate.angles );
		offset = vector_multiply( f, offset[ 0 ] ) - vector_multiply( r, offset[ 1 ] ) + ( 0, 0, offset[ 2 ] );
	}
	m = spawn( "script_model", crate.origin + offset );
	m setmodel( model );
	m.angles = angles;
	return m;
}

init()
{
	level.surv_armories = [];
	for ( a = 0; a < 3; a++ )
	{
		pos = level.surv.armories[ a ];
		trace = bullettrace( pos + ( 0, 0, 40 ), pos - ( 0, 0, 120 ), false, undefined );
		if ( trace[ "fraction" ] < 1 )
			pos = trace[ "position" ];
		crate = station( a, pos );
		crate.surv_index = a;
		crate.surv_open = false;
		// MW3's 3D icon over the crate, seen through walls: a rifle, a grenade, a jet (white silhouettes; grey while locked),
		// with the distance under it: a world waypoint the engine places every frame from the current view; the d3d9.dll
		// draws the distance (maps\_cod4mod_survival::world_labels names the points)
		way = newhudelem();
		way.x = crate.origin[ 0 ];
		way.y = crate.origin[ 1 ];
		way.z = crate.origin[ 2 ] + 64;
		way.color = ( 0.5, 0.5, 0.5 );
		way.alpha = 0.5;
		way.hidewheninmenu = true;
		way.surv_icon = strtok( "surv_way_weapons surv_way_equipment surv_way_air", " " )[ a ];
		w = 8;
		if ( a == 0 )
			w = 16; // the rifle picture is twice as wide
		way setshader( way.surv_icon, w, 8 );
		way setwaypoint( true );
		crate.surv_way = way;
		level.surv_armories[ a ] = crate;
	}
	level.surv_hint = maps\_cod4mod_survival::big_elem( 42, 1.2, "", ( 1, 1, 1 ) ); // centred under the crosshair, above CoD4's use prompt (70 to 100)
	level.surv_hint.alpha = 0;
	level.surv_hint_text = "";
	level.player thread proximity();
	level.player thread markers();
	if ( getdvarint( "cod4mod_surv_open" ) )
		for ( a = 0; a < 3; a++ )
			unlock_armory( a );
}

// MW3: the weapon armory opens after wave 1, equipment after wave 2, air support after wave 3
unlock( wave )
{
	if ( wave <= 3 )
		unlock_armory( wave - 1 );
}

unlock_armory( a )
{
	crate = level.surv_armories[ a ];
	if ( crate.surv_open )
		return;
	crate.surv_open = true;
	crate.surv_way.color = ( 1, 1, 1 );
	// MW3 shows the open armories on the minimap: maps\_cod4mod_survival::minimap_dots draws them
	maps\_cod4mod_survival::splash( level.surv_armory_titles[ a ] + " UNLOCKED", "", level.surv_armory_colors[ a ] );
	maps\_cod4mod_survival::log_line( "armory " + a + " unlocked at " + crate.origin );
}

hint( text )
{
	if ( level.surv_hint_text == text )
		return;
	level.surv_hint_text = text;
	if ( text == "" )
	{
		level.surv_hint.alpha = 0;
		return;
	}
	level.surv_hint settext( text );
	level.surv_hint.alpha = 1;
}

near_armory()
{
	best = undefined;
	for ( a = 0; a < level.surv_armories.size; a++ )
	{
		c = level.surv_armories[ a ];
		d = self.origin - c.origin;
		if ( d[ 0 ] * d[ 0 ] + d[ 1 ] * d[ 1 ] < 80 * 80 && d[ 2 ] > -40 && d[ 2 ] < 80 )
			best = c;
	}
	return best;
}

proximity()
{
	level endon( "surv_over" );
	held = 0;
	for ( ;; )
	{
		wait 0.05;
		if ( isdefined( self.surv_menu ) || !isdefined( level.surv_intro_done ) ) // no armory under the start banner
			continue;
		c = undefined;
		if ( !isdefined( self.surv_downed ) && !isdefined( self.surv_marking ) ) // no armory from the ground or while marking a strike
			c = self near_armory();
		if ( !isdefined( c ) )
		{
			self.surv_near_armory = undefined;
			hint( "" );
			held = 0;
			continue;
		}
		self.surv_near_armory = c;
		name = level.surv_armory_names[ c.surv_index ];
		if ( !c.surv_open )
		{
			hint( name + ": opens after wave " + ( c.surv_index + 1 ) );
			continue;
		}
		hint( "Hold [{+activate}] to open the " + name ); // the engine puts in the bound key (F by default)
		if ( self usebuttonpressed() )
			held += 0.05;
		else
			held = 0;
		if ( held >= 0.3 )
		{
			held = 0;
			hint( "" );
			self open_menu( c );
		}
	}
}

// The 3D icons: hidden near the crate or in a menu
markers()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		wait 0.05;
		for ( a = 0; a < level.surv_armories.size; a++ )
		{
			c = level.surv_armories[ a ];
			alpha = 0.5;
			if ( isdefined( self.surv_menu ) || distance( c.origin, self.origin ) < 110 || !isdefined( level.surv_intro_done ) ) // none over the start banner
				alpha = 0;
			else if ( c.surv_open )
				alpha = 0.95;
			c.surv_way.alpha = alpha;
		}
	}
}

// ---------------------------------------------------------------------------------
//	The list
// ---------------------------------------------------------------------------------
open_menu( crate )
{
	// MW3's armory: a menu with the mouse cursor (the d3d9.dll builds it in the pause menu from the rows below): click or
	// Enter buys, the highlighted row shows its picture, name, description and price; Back or Esc closes it
	a = crate.surv_index;
	items = level.surv_items[ a ];
	self.surv_menu = a;
	self.surv_menu_weapon = self getcurrentweapon();
	self disableweapons();
	maps\_cod4mod_survival::log_line( "menu open " + a + " items " + items.size );
	setdvar( "cod4mod_surv_buy", "" );
	all = items;
	tab = -1;
	if ( a == 0 && level.surv_tabs.size )
	{
		tab = 0; // the class of the gun in hand
		base = undefined;
		if ( isdefined( self.surv_menu_weapon ) )
			base = weapon_base( self.surv_menu_weapon );
		for ( i = 0; i < all.size && isdefined( base ); i++ )
			if ( all[ i ].weapon == base && isdefined( all[ i ].tab ) )
				for ( t = 0; t < level.surv_tabs.size; t++ )
					if ( level.surv_tabs[ t ] == all[ i ].tab )
						tab = t;
		items = self tab_items( all, tab );
	}
	menu_send( a, items, "", tab );
	self openmenu( "pausedmenu" );
	for ( ;; )
	{
		wait 0.05;
		if ( level.surv_over || !isdefined( self.surv_menu ) )
			break;
		buy = getdvar( "cod4mod_surv_buy" );
		cmd = getdvar( "cod4mod_surv_cmd" );
		if ( cmd == "close" )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			buy = "close";
		}
		if ( buy == "" )
			continue;
		setdvar( "cod4mod_surv_buy", "" );
		if ( buy == "close" )
			break;
		if ( getsubstr( buy, 0, 1 ) == "t" )
		{
			t = int( getsubstr( buy, 1 ) );
			if ( tab >= 0 && t >= 0 && t < level.surv_tabs.size )
			{
				tab = t;
				items = self tab_items( all, tab );
				result = "";
				if ( level.surv_tabs[ tab ] == "Upgrades" && !items.size )
					result = "No upgrades for the weapon in hand";
				maps\_cod4mod_survival::log_line( "armory tab " + level.surv_tabs[ tab ] + " rows " + items.size );
				menu_send( a, items, result, tab );
			}
			continue;
		}
		row = int( buy );
		if ( row >= 0 && row < items.size )
		{
			result = buy( items[ row ] );
			if ( tab >= 0 )
				items = self tab_items( all, tab ); // the gun in hand may have changed
			menu_send( a, items, result, tab );
		}
	}
	self closemenu();
	logstring( "armclose" );
	close_menu();
}

// the rows and the header for the d3d9.dll's armory menu
menu_send( a, items, result, tab )
{
	rows = int( min( items.size, 26 ) );
	for ( r = 0; r < rows; r++ )
	{
		it = items[ r ];
		icon = "";
		if ( isdefined( it.icon ) )
			icon = it.icon;
		logstring( "armrow " + r + " " + it.name + "^" + it.cost + "^" + self item_state( it ) + "^" + icon + "^" + item_text( it ) );
	}
	tabs = "";
	if ( isdefined( tab ) && tab >= 0 )
		for ( t = 0; t < level.surv_tabs.size; t++ )
		{
			if ( t )
				tabs += "^";
			tabs += level.surv_tabs[ t ];
		}
	else
		tab = -1;
	logstring( "armory " + a + "|" + self.surv_cash + "|" + level.surv_armory_titles[ a ] + "|" + result + "|" + rows + "|" + tabs + "|" + tab );
}

// one line about the item, as MW3's armory panel
item_text( it )
{
	switch ( it.kind )
	{
		case "weapon":
			return "Buy it, or buy its ammo when owned ($750)";
		case "attach":
			return "Mount it on the gun in hand (replaces its attachment)";
		case "ammo":
			return "Full ammo for every weapon you carry";
		case "grenade":
			return "A full set of " + it.name;
		case "claymore":
			return "Proximity mines: plant them, enemies set them off";
		case "c4":
			return "Remote explosives: throw, then detonate";
		case "armor":
			return "Absorbs 250 damage before your health";
		case "revive":
			return "Get back up once when you go down";
		case "airstrike":
			return "Mark a target: jets bomb the area";
		case "squad":
			return "A friendly squad fights with you";
	}
	return "";
}


item_state( it )
{
	if ( self.surv_rank < it.rank )
		return "RANK " + ( it.rank + 1 );
	if ( it.kind == "weapon" && isdefined( self owned_version( it.weapon ) ) )
		return "AMMO";
	if ( it.kind == "attach" && self hasweapon( it.weapon ) )
		return "OWNED";
	if ( it.kind == "armor" && self.surv_armor >= 250 )
		return "FULL";
	if ( it.kind == "revive" && self.surv_revives >= 1 )
		return "FULL";
	if ( it.kind == "squad" && isdefined( level.surv_squad_alive ) && level.surv_squad_alive > 0 )
		return "ACTIVE";
	if ( it.kind == "airstrike" && isdefined( level.surv_airstrike ) )
		return "ACTIVE";
	return "";
}

close_menu()
{
	p = level.player;
	p.surv_menu = undefined;
	if ( level.surv_over )
		return;
	p enableweapons();
	if ( isdefined( p.surv_switch_to ) && p hasweapon( p.surv_switch_to ) )
		p switchtoweapon( p.surv_switch_to );
	p.surv_switch_to = undefined;
	maps\_cod4mod_survival::log_line( "menu closed" );
}

// ---------------------------------------------------------------------------------
//	Buying
// ---------------------------------------------------------------------------------
buy( it )
{
	p = level.player;
	state = p item_state( it );
	cost = it.cost;
	if ( state == "AMMO" )
		cost = 750;
	if ( state != "" && state != "AMMO" )
	{
		maps\_cod4mod_survival::log_line( "buy " + it.weapon + " refused: " + state );
		if ( state == "FULL" || state == "ACTIVE" || state == "OWNED" )
			return "Already " + tolower( state );
		return "Requires rank " + ( it.rank + 1 );
	}
	if ( it.kind == "attach" && ( !isdefined( p.surv_menu_weapon ) || !isdefined( weapon_base( p.surv_menu_weapon ) ) || weapon_base( p.surv_menu_weapon ) != it.base || !p hasweapon( p.surv_menu_weapon ) ) )
		return "Hold the gun to upgrade";
	if ( p.surv_cash < cost )
	{
		maps\_cod4mod_survival::log_line( "buy " + it.weapon + " refused: cash " + p.surv_cash + " < " + cost );
		return "Not enough money";
	}
	p.surv_cash -= cost;
	maps\_cod4mod_survival::hud_update();
	maps\_cod4mod_survival::log_line( "bought " + it.kind + " " + it.weapon + " for " + cost + " cash left " + p.surv_cash );
	switch ( it.kind )
	{
		case "weapon":
			if ( state == "AMMO" )
			{
				p givemaxammo( p owned_version( it.weapon ) );
				return "Ammo refilled";
			}
			give_gun( it.weapon );
			return "Bought " + it.name;
		case "attach":
			attach( it );
			return it.name + " mounted";
		case "ammo":
			list = p getweaponslist();
			for ( i = 0; i < list.size; i++ )
				p givemaxammo( list[ i ] );
			return "Ammo refilled";
		case "grenade":
			if ( it.weapon == "flash_grenade" || it.weapon == "smoke_grenade_american" || it.weapon == "concussion_grenade" )
			{
				others = strtok( "flash_grenade smoke_grenade_american concussion_grenade", " " );
				for ( i = 0; i < others.size; i++ )
					if ( others[ i ] != it.weapon && isdefined( level.surv_level_weapons[ others[ i ] ] ) && p hasweapon( others[ i ] ) ) // hasweapon fails on a weapon the level lacks
						p takeweapon( others[ i ] );
				if ( it.weapon == "flash_grenade" )
					p setoffhandsecondaryclass( "flash" );
				else
					p setoffhandsecondaryclass( "smoke" );
			}
			p giveweapon( it.weapon );
			p givemaxammo( it.weapon );
			return it.name + " refilled";
		case "claymore":
			p giveweapon( it.weapon );
			p givemaxammo( it.weapon );
			p setactionslot( 4, "weapon", it.weapon );
			return it.name + ": select with the Claymore key";
		case "c4":
			p giveweapon( it.weapon );
			p givemaxammo( it.weapon );
			p setactionslot( 2, "weapon", it.weapon );
			return it.name + ": select with the C4 key";
		case "armor":
			p.surv_armor = 250;
			return "Body armor restored";
		case "revive":
			p.surv_revives = 1;
			maps\_cod4mod_survival::hud_update();
			return "Self-revive ready";
		case "airstrike":
			level thread airstrike();
			return "Close the armory and mark the target";
		case "squad":
			level thread squad();
			return "Friendly squad inbound";
	}
	return "";
}

// an upgrade: the gun in hand becomes its variant with the attachment, with the rounds it had (clip and reserve)
attach( it )
{
	p = level.player;
	old = p.surv_menu_weapon;
	clip = p getweaponammoclip( old );
	stock = p getweaponammostock( old );
	p takeweapon( old );
	p giveweapon( it.weapon );
	p setweaponammostock( it.weapon, stock );
	p setweaponammoclip( it.weapon, clip );
	p.surv_switch_to = it.weapon;
	p.surv_menu_weapon = it.weapon;
	maps\_cod4mod_survival::log_line( "attach " + old + " -> " + it.weapon + " clip " + clip + "/" + p getweaponammoclip( it.weapon ) + " stock " + stock + "/" + p getweaponammostock( it.weapon ) );
}

give_gun( weapon )
{
	p = level.player;
	primaries = p getweaponslistprimaries();
	if ( primaries.size >= 2 )
	{
		drop = p.surv_menu_weapon;
		if ( !isdefined( drop ) || drop == "none" || !p hasweapon( drop ) )
			drop = primaries[ primaries.size - 1 ];
		for ( i = 0; i < primaries.size; i++ )
			if ( primaries[ i ] == drop )
				p takeweapon( drop );
	}
	p giveweapon( weapon );
	p givemaxammo( weapon );
	p.surv_switch_to = weapon;
	p.surv_menu_weapon = weapon;
}

// ---------------------------------------------------------------------------------
//	Air support: an airstrike on the spot the player marks with Fire, a friendly squad from the level's allies
// ---------------------------------------------------------------------------------
airstrike()
{
	level endon( "surv_over" );
	level.surv_airstrike = true;
	p = level.player;
	while ( isdefined( p.surv_menu ) )
		wait 0.05;
	wait 0.3;
	h = maps\_cod4mod_survival::big_elem( 42, 1.2, "AIRSTRIKE: aim and press FIRE", ( 1, 0.6, 0.4 ) ); // where the armory hint is (hidden meanwhile)
	p.surv_marking = true;
	spot = undefined;
	for ( t = 0; t < 15; t += 0.05 )
	{
		if ( p attackbuttonpressed() || getdvar( "cod4mod_surv_cmd" ) == "mark" )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			eye = p geteye();
			trace = bullettrace( eye, eye + vector_multiply( anglestoforward( p getplayerangles() ), 12000 ), false, p );
			spot = trace[ "position" ];
			break;
		}
		wait 0.05;
	}
	h destroy();
	p.surv_marking = undefined;
	if ( !isdefined( spot ) )
	{
		// no mark: the strike goes to the nearest group of enemies
		ai = maps\_cod4mod_survival_ai::alive_enemies();
		if ( !ai.size )
		{
			level.surv_airstrike = undefined;
			return;
		}
		spot = getclosest( p.origin, ai ).origin;
	}
	maps\_cod4mod_survival::splash( "AIRSTRIKE INBOUND", "Danger close. Stay clear of the mark.", ( 1, 0.6, 0.4 ) );
	maps\_cod4mod_survival::log_line( "airstrike at " + spot );
	wait 3;
	dir = vectornormalize( ( spot[ 0 ] - p.origin[ 0 ], spot[ 1 ] - p.origin[ 1 ], 0 ) );
	if ( dir[ 0 ] == 0 && dir[ 1 ] == 0 )
		dir = ( 1, 0, 0 );
	side = ( 0 - dir[ 1 ], dir[ 0 ], 0 );
	for ( i = 0; i < 8; i++ )
	{
		off = vector_multiply( dir, ( i - 3.5 ) * 110 ) + vector_multiply( side, randomintrange( -120, 120 ) );
		at = spot + off;
		trace = bullettrace( at + ( 0, 0, 400 ), at - ( 0, 0, 400 ), false, undefined );
		if ( trace[ "fraction" ] < 1 )
			at = trace[ "position" ];
		playfx( level.surv_fx, at );
		thread boom_sound( at );
		safe = distance( at, p.origin ) < 450;
		if ( safe )
			p enableinvulnerability();
		radiusdamage( at + ( 0, 0, 16 ), 420, 1200, 120, p );
		if ( safe )
			p disableinvulnerability();
		earthquake( 0.5, 0.8, at, 1600 );
		wait 0.18;
	}
	level.surv_airstrike = undefined;
}

boom_sound( at )
{
	org = spawn( "script_origin", at );
	org playsound( level.surv.boom_sound );
	wait 5;
	org delete();
}

squad()
{
	level endon( "surv_over" );
	spawners = level.surv_spawners[ "ally" ];
	if ( !spawners.size )
		return;
	level.surv_squad_alive = 0;
	spot = maps\_cod4mod_survival_ai::spawn_point( 400, 900 );
	for ( i = 0; i < 3; i++ )
	{
		s = spawners[ i % spawners.size ];
		s.origin = spot + ( randomintrange( -40, 40 ), randomintrange( -40, 40 ), 8 );
		s.count = 1;
		guy = s stalingradspawn();
		if ( spawn_failed( guy ) )
			continue;
		level.surv_squad_alive++;
		guy thread squad_guy();
		wait 0.3;
	}
	maps\_cod4mod_survival::log_line( "squad spawned " + level.surv_squad_alive + " at " + spot );
}

squad_guy()
{
	self notify( "stop_going_to_node" );
	self.health = 500;
	self.maxhealth = 500;
	self.baseaccuracy = 1.3;
	self.ignoreall = false;
	self.ignoreme = false;
	self.fixednode = false;
	self.a.disableLongDeath = true;
	self thread squad_follow();
	self waittill( "death" );
	level.surv_squad_alive--;
}

squad_follow()
{
	self endon( "death" );
	wait 0.05;
	self notify( "stop_going_to_node" );
	for ( ;; )
	{
		self.goalradius = 384;
		// allies may not follow the player entity off a friendly chain (fatal error): go to his position
		self setgoalpos( level.player.origin );
		wait 2;
	}
}

// ---------------------------------------------------------------------------------
//	Test aids
// ---------------------------------------------------------------------------------
warp( a )
{
	c = level.surv_armories[ a ];
	p = level.player;
	dir = vectornormalize( ( p.origin[ 0 ] - c.origin[ 0 ], p.origin[ 1 ] - c.origin[ 1 ], 0 ) );
	spot = c.origin + vector_multiply( dir, 56 ) + ( 0, 0, 8 );
	nodes = getallnodes(); // stand on the path network, as a walking player would
	best = undefined;
	for ( i = 0; i < nodes.size; i++ )
	{
		d = distancesquared( nodes[ i ].origin, c.origin );
		if ( d > 44 * 44 && d < 76 * 76 && ( !isdefined( best ) || distancesquared( nodes[ i ].origin, spot ) < distancesquared( best.origin, spot ) ) )
			best = nodes[ i ];
	}
	if ( isdefined( best ) )
		spot = best.origin + ( 0, 0, 4 );
	p setorigin( spot );
	p setplayerangles( vectortoangles( c.origin - spot ) );
}

test_buy( row )
{
	p = level.player;
	c = p near_armory();
	if ( !isdefined( c ) )
		return;
	items = level.surv_items[ c.surv_index ];
	if ( row < items.size )
		maps\_cod4mod_survival::log_line( "test buy: " + buy( items[ row ] ) );
}

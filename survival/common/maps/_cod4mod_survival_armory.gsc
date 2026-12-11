#include common_scripts\utility;
#include maps\_utility;

// Survival armories (MW3): weapon, equipment and air support crates at the map's armory spots.
// Walk up, hold Use to open the list; Fire / Aim move through it, Use buys, Melee or walking away closes it.
// The items come from the map data (tools/survival.py): only the level's own weapons can be given.
// Row: "kind|weapon|name|cost|rank".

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
	level.surv_armory_marks = strtok( "WEAPONS,EQUIPMENT,AIR SUPPORT", "," );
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
			if ( it.kind == "weapon" || it.kind == "grenade" || it.kind == "claymore" || it.kind == "c4" )
			{
				precacheitem( it.weapon ); // the MP-map levels load the whole armory; SP wants each weapon precached
				it.icon = logstring( "icon " + it.weapon ); // the d3d9.dll answers with the weapon's HUD icon material
			}
			else if ( it.kind == "ammo" )
				it.icon = "compass_objpoint_ammo";
			else if ( it.kind == "airstrike" )
				it.icon = "compass_objpoint_airstrike";
			if ( isdefined( it.icon ) && it.icon != "" )
				precacheshader( it.icon );
			else
				it.icon = undefined;
			level.surv_items[ a ][ level.surv_items[ a ].size ] = it;
		}
	}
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
		crate = spawn( "script_model", pos );
		crate setmodel( level.surv.crate );
		crate.angles = ( 0, level.surv.armory_yaw[ a ], 0 );
		crate.surv_index = a;
		crate.surv_open = false;
		icon = maps\_cod4mod_survival::big_elem( 0, 1, level.surv_armory_marks[ a ], ( 0.6, 0.6, 0.6 ) );
		icon.font = "default";
		icon.alpha = 0;
		icon.sort = 2;
		icon.hidewheninmenu = true;
		crate.surv_icon = icon;
		// MW3's 3D icon over the crate, seen through walls: a rifle, a grenade, a jet (white silhouettes; grey while locked)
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
	level.surv_hint = maps\_cod4mod_survival::big_elem( 110, 1.2, "", ( 1, 1, 1 ) );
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
	crate.surv_icon.color = level.surv_armory_colors[ a ];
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
		if ( isdefined( self.surv_menu ) )
			continue;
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
		hint( "Hold USE to open the " + name );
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

// MW3 shows the armories on screen: a label over each crate (world waypoints need materials the levels do not have)
markers()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		wait 0.05;
		fov = getdvarfloat( "cg_fov" );
		if ( fov < 10 )
			fov = 65;
		scale = 320 * cos( fov / 2 ) / sin( fov / 2 );
		eye = self geteye();
		angles = self getplayerangles();
		f = anglestoforward( angles );
		r = anglestoright( angles );
		u = anglestoup( angles );
		for ( a = 0; a < level.surv_armories.size; a++ )
		{
			c = level.surv_armories[ a ];
			e = c.surv_icon;
			d = c.origin + ( 0, 0, 44 ) - eye;
			z = vectordot( d, f );
			w = c.surv_way;
			dist = distance( c.origin, self.origin );
			if ( isdefined( self.surv_menu ) || dist < 110 )
				w.alpha = 0;
			else if ( c.surv_open )
				w.alpha = 0.95;
			else
				w.alpha = 0.5;
			if ( isdefined( self.surv_menu ) || z < 32 || dist < 110 )
			{
				e.alpha = 0;
				continue;
			}
			e.x = vectordot( d, r ) / z * scale;
			e.y = 0 - vectordot( d, u ) / z * scale;
			if ( e.x < -420 || e.x > 420 || e.y < -230 || e.y > 230 )
			{
				e.alpha = 0;
				continue;
			}
			e.alpha = 0.45;
			if ( c.surv_open )
				e.alpha = 0.9;
		}
	}
}

// ---------------------------------------------------------------------------------
//	The list
// ---------------------------------------------------------------------------------
open_menu( crate )
{
	a = crate.surv_index;
	items = level.surv_items[ a ];
	self.surv_menu = a;
	self.surv_menu_weapon = self getcurrentweapon();
	self disableweapons();
	maps\_cod4mod_survival::log_line( "menu open " + a + " items " + items.size );
	m = [];
	rows = int( min( items.size, 10 ) );
	h = 40 + rows * 16 + 30;
	top = 240 - h / 2;
	m[ "back" ] = maps\_cod4mod_survival::bar_elem( 180, 240, 280, h, ( 0, 0, 0 ), 0.75 );
	m[ "back" ].horzalign = "fullscreen";
	m[ "back" ].vertalign = "fullscreen";
	m[ "head" ] = maps\_cod4mod_survival::bar_elem( 180, top + 12, 280, 22, level.surv_armory_colors[ a ] * 0.35, 0.9 );
	m[ "head" ].horzalign = "fullscreen";
	m[ "head" ].vertalign = "fullscreen";
	m[ "title" ] = menu_text( 190, top + 12, 1.4, level.surv_armory_titles[ a ], level.surv_armory_colors[ a ] );
	m[ "dollar" ] = menu_text( 385, top + 12, 1.4, "$", ( 0.55, 1, 0.55 ) );
	m[ "cash" ] = menu_text( 395, top + 12, 1.4, "", ( 0.55, 1, 0.55 ) );
	m[ "sel" ] = maps\_cod4mod_survival::bar_elem( 182, 0, 276, 15, ( 1, 1, 1 ), 0.18 );
	m[ "sel" ].horzalign = "fullscreen";
	m[ "sel" ].vertalign = "fullscreen";
	for ( r = 0; r < rows; r++ )
	{
		m[ "name" + r ] = menu_text( 190, top + 36 + r * 16, 1.2, "", ( 1, 1, 1 ) );
		m[ "cost" + r ] = menu_text( 380, top + 36 + r * 16, 1.2, "", ( 0.55, 1, 0.55 ) );
		m[ "cost" + r ].alignx = "right";
		m[ "state" + r ] = menu_text( 450, top + 36 + r * 16, 1.0, "", ( 1, 0.6, 0.5 ) );
		m[ "state" + r ].alignx = "right";
	}
	// the highlighted item's picture beside the list (MW3's armory shows the weapon), where the level has an icon for it
	m[ "pic_back" ] = maps\_cod4mod_survival::bar_elem( 464, 240, 140, 92, ( 0, 0, 0 ), 0.75 ); // y is the middle
	m[ "pic_back" ].horzalign = "fullscreen";
	m[ "pic_back" ].vertalign = "fullscreen";
	m[ "pic" ] = maps\_cod4mod_survival::bar_elem( 470, 232, 128, 64, ( 1, 1, 1 ), 0 );
	m[ "pic" ].horzalign = "fullscreen";
	m[ "pic" ].vertalign = "fullscreen";
	m[ "pic" ].sort = 6;
	m[ "pic_name" ] = menu_text( 534, 276, 1.1, "", ( 1, 1, 1 ) );
	m[ "pic_name" ].alignx = "center";
	m[ "info" ] = menu_text( 320, top + h - 26, 1.1, "", ( 1, 0.85, 0.3 ) );
	m[ "info" ].alignx = "center";
	m[ "keys" ] = menu_text( 320, top + h - 12, 1.0, "FIRE next    AIM previous    USE buy    MELEE close", ( 0.8, 0.8, 0.8 ) );
	m[ "keys" ].alignx = "center";
	self.surv_menu_elems = m;
	self.surv_menu_rows = rows;
	self.surv_menu_top = top;
	sel = 0;
	if ( isdefined( self.surv_last_sel ) && isdefined( self.surv_last_sel[ a ] ) && self.surv_last_sel[ a ] < items.size )
		sel = self.surv_last_sel[ a ];
	menu_draw( items, sel );

	last_fire = true;
	last_ads = true;
	last_use = true;
	for ( ;; )
	{
		wait 0.05;
		if ( level.surv_over || !isdefined( self.surv_menu ) )
			break;
		if ( self meleebuttonpressed() || distance( self.origin, crate.origin ) > 110 )
			break;
		fire = self attackbuttonpressed();
		ads = self adsbuttonpressed();
		use = self usebuttonpressed();
		cmd = getdvar( "cod4mod_surv_cmd" );
		if ( cmd == "next" || cmd == "prev" || cmd == "buyrow" || cmd == "close" )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			if ( cmd == "close" )
				break;
		}
		if ( ( fire && !last_fire ) || cmd == "next" )
			sel = ( sel + 1 ) % items.size;
		if ( ( ads && !last_ads ) || cmd == "prev" )
			sel = ( sel + items.size - 1 ) % items.size;
		if ( ( use && !last_use ) || cmd == "buyrow" )
			m[ "info" ] settext( buy( items[ sel ] ) );
		if ( fire != last_fire || ads != last_ads || use != last_use || cmd != "" )
			menu_draw( items, sel );
		last_fire = fire;
		last_ads = ads;
		last_use = use;
	}
	if ( !isdefined( self.surv_last_sel ) )
		self.surv_last_sel = [];
	self.surv_last_sel[ a ] = sel;
	close_menu();
}

menu_text( x, y, scale, text, color )
{
	e = maps\_cod4mod_survival::text_elem( "LEFT", x, y, scale, text, color );
	e.horzalign = "fullscreen";
	e.vertalign = "fullscreen";
	e.sort = 6;
	return e;
}

menu_draw( items, sel )
{
	m = self.surv_menu_elems;
	rows = self.surv_menu_rows;
	first = 0;
	if ( sel >= rows )
		first = sel - rows + 1;
	for ( r = 0; r < rows; r++ )
	{
		it = items[ first + r ];
		m[ "name" + r ] settext( it.name );
		m[ "cost" + r ] settext( "$" + it.cost );
		state = item_state( it );
		m[ "state" + r ] settext( state );
		color = ( 1, 1, 1 );
		if ( state != "" && state != "OWNED" && state != "AMMO" )
			color = ( 0.55, 0.55, 0.55 );
		m[ "name" + r ].color = color;
	}
	m[ "sel" ].y = self.surv_menu_top + 36 + ( sel - first ) * 16;
	it = items[ sel ];
	if ( isdefined( it.icon ) )
	{
		m[ "pic" ] setshader( it.icon, 128, 64 );
		m[ "pic" ].alpha = 1;
	}
	else
		m[ "pic" ].alpha = 0;
	m[ "pic_name" ] settext( it.name );
	m[ "cash" ] setvalue( self.surv_cash );
}

item_state( it )
{
	if ( self.surv_rank < it.rank )
		return "RANK " + ( it.rank + 1 );
	if ( it.kind == "weapon" && self hasweapon( it.weapon ) )
		return "AMMO";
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
	if ( !isdefined( p.surv_menu_elems ) )
	{
		p.surv_menu = undefined;
		return;
	}
	keys = getarraykeys( p.surv_menu_elems );
	for ( i = 0; i < keys.size; i++ )
		p.surv_menu_elems[ keys[ i ] ] destroy();
	p.surv_menu_elems = undefined;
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
		if ( state == "FULL" || state == "ACTIVE" )
			return "Already " + tolower( state );
		return "Requires rank " + ( it.rank + 1 );
	}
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
				p givemaxammo( it.weapon );
				return "Ammo refilled";
			}
			give_gun( it.weapon );
			return "Bought " + it.name;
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
					if ( others[ i ] != it.weapon && p hasweapon( others[ i ] ) )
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
	h = maps\_cod4mod_survival::big_elem( 60, 1.2, "AIRSTRIKE: aim at the target and press FIRE", ( 1, 0.6, 0.4 ) );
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

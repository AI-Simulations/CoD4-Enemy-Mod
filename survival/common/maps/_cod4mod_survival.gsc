#include common_scripts\utility;
#include maps\_utility;

// Call of Duty 4 Survival: MW3's Survival mode as far as single player 1.7 allows.
// The map's main() (survival\<map>\maps\<map>.gsc, tools/survival.py) builds the map data, calls preload() before
// maps\_load::main() and start() after it. The AI is in _cod4mod_survival_ai.gsc, the armories in _cod4mod_survival_armory.gsc,
// the MW3 tables in _cod4mod_survival_tables.gsc. Dvars: cod4mod_surv_xp (XP, kept with seta), cod4mod_surv_best_<map>.
// Test-only dvar (does nothing unless set): cod4mod_surv_cmd, see test_commands().

preload( cfg )
{
	level.surv = cfg;
	level.surv_over = false;
	setdvar( "cod4mod_surv_cmd", "" );
	precachemodel( cfg.crate );
	models = strtok( "com_laptop_2_open com_transistor_radio weapon_ak47 weapon_m4grunt_sp weapon_claymore weapon_c4", " " ); // the armory stations
	for ( i = 0; i < models.size; i++ )
		precachemodel( models[ i ] );
	precacheshader( "white" );
	precacheshader( "black" );
	precacheshader( "damage_feedback" );
	precacheshader( "objective" );
	precacheshader( "compass_objpoint_ammo" );
	precacheshader( "compass_objpoint_helicopter" );
	precacheshader( "overlay_low_health" );
	precacheshader( "specialty_pistoldeath" );
	precachemenu( "pausedmenu" ); // the end screen's buttons and the armory menu (the d3d9.dll builds both in it; openmenu)
	precacheshader( "surv_way_weapons" ); // the 3D icons (effect materials of mod.ff)
	precacheshader( "surv_way_equipment" );
	precacheshader( "surv_way_air" );
	precacheshader( "surv_way_kill" );
	precacheshader( "compass_objpoint_airstrike" );
	icons = strtok( "rank_pfc1 rank_cpl1 rank_sgt1 rank_ssgt1 rank_gysgt1 rank_msgt1 rank_mgysgt1 rank_2ndlt1 rank_1stlt1 rank_capt1 rank_maj1 rank_ltcol1 rank_col1 rank_bgen1 rank_majgen1 rank_ltgen1 rank_gen1", " " );
	for ( i = 0; i < icons.size; i++ )
		precacheshader( icons[ i ] ); // rank insignia from survival\zone\mod.ff (the d3d9.dll loads it)
	// CoD4 multiplayer's minimap (the d3d9.dll draws the compass menu as multiplayer's, top left): the map's own picture
	maps\_compass::setupMiniMap( "compass_map_mp_" + getsubstr( getdvar( "mapname" ), 5 ) ); // level.script comes with _load
	if ( isdefined( cfg.compass_range ) )
		setsaveddvar( "compassMaxRange", cfg.compass_range ); // the MP map's own minimap scale (SP's default shows far more)
	level.surv_fx = loadfx( cfg.fx );
	level.surv_fx_small = loadfx( cfg.fx_small );
	remove_mission_triggers();
	maps\_cod4mod_survival_ai::preload();
	maps\_cod4mod_survival_armory::preload();
}

// The mission's own triggers start its spawners, scenes, saves and objectives: none of them may run.
remove_mission_triggers()
{
	keep = [];
	keep[ "water" ] = true;
	keep[ "ambient_volume" ] = true;
	keep[ "trigger_fog" ] = true;
	keep[ "trigger_location" ] = true; // battle chatter volumes
	keep[ "trigger_landmark" ] = true;
	// triggers that belong to props (TVs, lights) are not the mission's: keep the ones a prop targets
	props = array_combine( getentarray( "script_model", "classname" ), getentarray( "script_brushmodel", "classname" ) );
	for ( i = 0; i < props.size; i++ )
		if ( isdefined( props[ i ].target ) )
			keep[ props[ i ].target ] = true;
	types = strtok( "trigger_multiple trigger_once trigger_use trigger_use_touch trigger_radius trigger_lookat trigger_damage trigger_friendlychain trigger_disk", " " );
	n = 0;
	for ( t = 0; t < types.size; t++ )
	{
		trigs = getentarray( types[ t ], "classname" );
		for ( i = 0; i < trigs.size; i++ )
		{
			if ( isdefined( trigs[ i ].targetname ) && isdefined( keep[ trigs[ i ].targetname ] ) )
				continue;

			trigs[ i ] delete();
			n++;
		}
	}
	level.surv_removed_triggers = n;
	// hiding-door guys need the mission's triggers: drop them before _load sets them up
	doors = getentarray( "hiding_door_spawner", "script_noteworthy" );
	for ( i = 0; i < doors.size; i++ )
		doors[ i ] delete();
	// Remove leftover MP gametype clip brushes (S&D/Sabotage/HQ/Domination invisible walls)
	brushes = getentarray( "script_brushmodel", "classname" );
	for ( i = 0; i < brushes.size; i++ )
	{
		b = brushes[ i ];
		if ( isdefined( b.targetname ) && b.targetname == "surv_station_clip" )
			continue;
		if ( isdefined( b.script_gameobjectname ) && b.script_gameobjectname != "" )
		{
			b connectpaths();
			b notsolid();
			b delete();
		}
	}
}

start()
{
	level.early_level[ level.script ] = false; // _gameskill's take-cover hint looks the level up there (campaign levels only)
	setdvar( "cod4mod_surv_again", "devmap " + level.script ); // Restart Survival and Play Again (the d3d9.dll's pause menu rows)
	logstring( "feel " + level.surv.level_weapons ); // MW3 aim, sprint, raise and reload times (d3d9.dll weaponFeel)
	cfg = level.surv;
	p = level.player;
	wait 0.05;
	waittillframeend;
	logstring( "surv_loaded" ); // the level runs: the d3d9.dll takes its loading screen away
	remove_mission_ai();
	if ( isdefined( anim ) && isdefined( anim.chatInitialized ) )
		battlechatter_on( "axis" );
	setsaveddvar( "ai_friendlyFireBlockDuration", 0 );
	cfg.start = open_start( cfg );
	p setorigin( cfg.start );
	p setplayerangles( ( 0, cfg.yaw, 0 ) );
	p logstring( "keep_alive" ); // the run ends with the summary, never with the engine's death screen
	level.friendlyfiredisabled = 1;

	p.surv_cash = 0;
	p.surv_kills = 0;
	p.surv_headshots = 0;
	p.surv_xp_earned = 0;
	p.surv_cash_earned = 0;
	p.surv_armor = 250;
	p.surv_revives = 0;
	if ( cfg.tier <= 3 )
		p.surv_revives = 1; // MW3 tiers 1-3 start with one self-revive
	p.surv_shots = 0;
	p.surv_hits = 0;
	p.surv_wave_damage = 0;
	p.surv_damage_taken = 0;
	p.surv_xp = getdvarint( "cod4mod_surv_xp" );
	level.surv_rank_xp = maps\_cod4mod_survival_tables::rank_xp();
	p.surv_rank = rank_of( p.surv_xp );
	level.surv_wave = 0;
	level.surv_cleared = 0;
	level.surv_left = 0;
	level.surv_start_time = gettime();
	level.surv_intermission = true;

	remove_mission_helicopters();
	loadout();
	health_setup();
	p thread health_keep();
	p thread health_regen();
	p thread attacker_accuracy();
	p thread armor_think();
	p thread death_watch();
	p thread shots_think();
	hud_init();
	maps\_cod4mod_survival_ai::init();
	maps\_cod4mod_survival_armory::init();
	level thread waves();
	level thread test_commands();
	level thread test_log();
	log_line( "start " + level.script + " tier " + cfg.tier + " triggers removed " + level.surv_removed_triggers + " xp " + p.surv_xp + " rank " + p.surv_rank );
}

// the first of the generated start candidates with no roof over it (a room's ceiling is well under 400 units up)
open_start( cfg )
{
	if ( !isdefined( cfg.starts ) )
		return cfg.start;
	for ( i = 0; i < cfg.starts.size; i++ )
	{
		s = cfg.starts[ i ];
		trace = bullettrace( s + ( 0, 0, 72 ), s + ( 0, 0, 872 ), false, undefined );
		if ( trace[ "fraction" ] * 800 > 400 )
		{
			log_line( "start candidate " + i + " under open sky at " + s );
			return s;
		}
	}
	log_line( "no start candidate under open sky" );
	return cfg.start;
}

// the mission's helicopters hang idle in the air without their scripts, and one that dies wants crash locations the
// levels do not have: they go; Survival spawns its own
remove_mission_helicopters()
{
	vehicles = getentarray( "script_vehicle", "classname" );
	n = 0;
	for ( i = 0; i < vehicles.size; i++ )
	{
		m = vehicles[ i ].model;
		if ( issubstr( m, "mi-28" ) || issubstr( m, "mi24" ) || issubstr( m, "mi17" ) || issubstr( m, "cobra" ) || issubstr( m, "blackhawk" ) || issubstr( m, "ch46" ) || issubstr( m, "seaknight" ) )
		{
			vehicles[ i ] delete();
			n++;
		}
	}
	log_line( "mission helicopters removed " + n );
}

remove_mission_ai()
{
	ai = getaiarray();
	for ( i = 0; i < ai.size; i++ )
	{
		if ( isdefined( ai[ i ].magic_bullet_shield ) )
			ai[ i ] stop_magic_bullet_shield();
		ai[ i ] delete();
	}
}

// MW3: a pistol and grenades; here the level's own pistol and frags.
loadout()
{
	p = level.player;
	p takeallweapons();
	pistol = level.surv.pistol;
	p giveweapon( pistol );
	p givemaxammo( pistol );
	first = pistol;
	if ( level.surv.tier == 4 )
	{
		if ( has_level_weapon( "m16_reflex_mp" ) )
			first = "m16_reflex_mp";
		else if ( has_level_weapon( "m16_basic" ) )
			first = "m16_basic";
		if ( first != pistol )
		{
			p giveweapon( first );
			p givemaxammo( first );
		}
	}
	if ( level.surv.tier <= 2 && has_level_weapon( "fraggrenade" ) )
	{
		p giveweapon( "fraggrenade" );
		p setweaponammoclip( "fraggrenade", 2 );
	}
	if ( level.surv.tier < 4 && has_level_weapon( "flash_grenade" ) )
	{
		p setoffhandsecondaryclass( "flash" );
		p giveweapon( "flash_grenade" );
		p setweaponammoclip( "flash_grenade", 2 );
	}
	p setactionslot( 1, "" );
	p setactionslot( 2, "" );
	p setactionslot( 3, "altMode" );
	p setactionslot( 4, "" );
	if ( isdefined( level.nightvision_enabled ) || isdefined( level.surv.night ) )
		p setactionslot( 1, "nightvision" );
	p switchtoweapon( first );
}

has_level_weapon( name )
{
	return isdefined( level.surv_level_weapons[ name ] );
}

// ---------------------------------------------------------------------------------
//	Health and armor. SP has no damage callback: the damage notify comes after the hit,
//	so the armor gives back what it soaks, and a hit that would kill ends the run
//	(keep_alive keeps the engine from killing the player first).
// ---------------------------------------------------------------------------------
// The player has 4 times the normal health here: 400 points (MW3 Survival doubles it; CoD4's AI hits harder). The engine
// runs at maxhealth 400, so a point of damage is a point of health and _gameskill's red overlay, breathing and
// regeneration (all on health / maxhealth) show the real danger: near death looks near death. keep_alive stops the engine
// at 1, where the run ends (or last stand starts). Armor (250) soaks hits first: the script gives the soaked part back.
health_setup()
{
	p = level.player;
	p.maxhealth = 400;
	p.health = 400;
	p.surv_last_health = p.health;
}

// test aid: the health every 0.25 s for 9 s after a "hurt"
health_trace()
{
	self notify( "health_trace" );
	self endon( "health_trace" );
	t0 = gettime();
	s = "";
	for ( i = 0; i < 36; i++ )
	{
		s += " " + self.health;
		wait 0.25;
	}
	log_line( "health trace (0.25 s):" + s + " maxhealth " + self.maxhealth + " hurt " + self.surv_hurt_time + " now " + gettime() + " downed " + isdefined( self.surv_downed ) );
}

// test aid: the ground speed every 0.1 s for n s (sprint measurements), then the movement dvars
speed_trace( n )
{
	s = "";
	last = self.origin;
	for ( i = 0; i < n * 10; i++ )
	{
		wait 0.1;
		d = self.origin - last;
		self setorigin( last ); // back to the start: a straight run never meets a wall
		s += " " + int( length( ( d[ 0 ], d[ 1 ], 0 ) ) * 10 );
	}
	log_line( "speed trace (0.1 s):" + s );
	v = "";
	foreach_dvar = strtok( "g_speed player_sprintTime player_sprintSpeedScale player_sprintMinTime player_sprintRechargePause player_adsExitDelay player_backSpeedScale player_strafeSpeedScale jump_height player_meleeRange aim_automelee_range bg_viewKickScale", " " );
	for ( i = 0; i < foreach_dvar.size; i++ )
		v += " " + foreach_dvar[ i ] + " " + getdvar( foreach_dvar[ i ] );
	log_line( "move dvars:" + v );
}

// MW3 Special Ops health on Regular, solo (_gameskill solo_player_in_special_ops): damage x 100/350, health back to full
// 2 s after the last hit (4.5 s after falling to 2 % or less, red flashing); the first time a hit
// would kill, the player cannot die for 3 s (death invulnerable time, again after a full recovery); melee x 0.5.
// _gameskill's own regeneration does not run in Survival, so this replaces it.
health_regen()
{
	level endon( "surv_over" );
	self.surv_hurt_time = 0;
	for ( n = 0; ; n++ )
	{
		if ( n % 20 == 0 )
		{
			setsaveddvar( "player_damageMultiplier", 100 / 350 ); // _gameskill sets CoD4's 100/275 at load
			setsaveddvar( "player_meleeDamageMultiplier", 0.5 );
		}
		wait 0.05;
		if ( isdefined( self.surv_downed ) || self.health <= 0 )
			continue;
		if ( self.health >= self.maxhealth )
		{
			self.surv_very_hurt = undefined;
			self.surv_dit_used = undefined;
			continue;
		}
		if ( self.health <= self.maxhealth * 0.02 )
			self.surv_very_hurt = true;
		since = gettime() - self.surv_hurt_time;
		if ( since < 2000 )
			continue;
		if ( isdefined( self.surv_very_hurt ) && since < 4500 )
			continue;
		self set_health( self.maxhealth );
		self.surv_last_health = self.health;
		if ( self.health >= self.maxhealth )
			log_line( "regen full " + ( gettime() - self.surv_hurt_time ) + " ms after the last hit" );
	}
}

// A player's health set from a script sets its maxhealth to the same value, and setnormalhealth scales by the engine's
// own 100: set the health, then the maxhealth back to 400.
set_health( v )
{
	self.health = int( min( 400, max( 1, v ) ) );
	self.maxhealth = 400;
}

// MW3 Special Ops sets ai_accuracy_attackercountDecrease 0.6: each further enemy shooting at the player aims worse.
// CoD4 has no such dvar; the player's attackeraccuracy does it (counted up to 3 attackers: x1, x0.6, x0.36).
attacker_accuracy()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		n = 0;
		ai = getaiarray( "axis" );
		for ( i = 0; i < ai.size; i++ )
			if ( isdefined( ai[ i ].enemy ) && ai[ i ].enemy == self && ai[ i ] cansee( self ) )
				n++;
		f = 1;
		for ( i = 1; i < min( n, 3 ); i++ )
			f *= 0.6;
		self.attackeraccuracy = f;
		self.surv_attackers = n;
		wait 0.25;
	}
}

// An AI bullet hits as hard as the MW3 Survival enemy's gun that stands for the CoD4 one (iw5_*_mp damage, linear from
// maxDamageRange to minDamageRange), times _gameskill's 100/350. CoD4's single-player AI rifles hit about twice as hard.
mw3_hit( weapon, dist )
{
	w = tolower( weapon );
	pairs = strtok( "ak74u:42,17,600,750 ak47:49,25,1250,1800 g36c:40,25,900,1600 g3:49,25,800,1900 m4:42,20,800,1400 m16:45,25,1000,2000 m14:75,49,1000,2000 mp5:42,20,600,800 uzi:35,20,400,600 p90:42,20,600,750 skorpion:30,20,900,1500 rpd:40,25,1200,1600 m60:50,30,700,1500 saw:40,25,750,1500 winchester:25,5,400,700 m1014:25,5,400,700 beretta:49,17,550,800 usp:40,17,450,1000 colt:40,17,450,1000 deserteagle:49,25,350,1200 dragunov:70,70,4000,5000 m40a3:98,98,4000,5000 remington:98,98,4000,5000 barrett:98,98,4000,5000", " " );
	for ( i = 0; i < pairs.size; i++ )
	{
		kv = strtok( pairs[ i ], ":" );
		if ( !issubstr( w, kv[ 0 ] ) )
			continue;
		v = strtok( kv[ 1 ], "," );
		hi = int( v[ 0 ] );
		lo = int( v[ 1 ] );
		near = int( v[ 2 ] );
		far = int( v[ 3 ] );
		d = hi;
		if ( dist >= far )
			d = lo;
		else if ( dist > near )
			d = hi + ( lo - hi ) * ( dist - near ) / ( far - near );
		return int( max( 1, d * 100 / 350 + 0.5 ) );
	}
	return undefined;
}

health_keep()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		self.surv_last_health = self.health;
		if ( self.surv_armor > 0 )
			self.dogs_dont_instant_kill = true; // dogs bite like any hit: their scripted kill would skip last stand and leave its HUD
		else
			self.dogs_dont_instant_kill = true;
		wait 0.05;
	}
}

health_points( engine )
{
	return engine;
}

armor_think()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		self waittill( "damage", amount, attacker, direction, point, type );
		if ( amount <= 0 )
			continue;
		if ( isdefined( self.surv_downed ) )
		{
			// in last stand, real enemy fire drains the getup bar proportionally after brief grace
			if ( gettime() - self.surv_downed_time > 800 && gettime() - self.surv_getup_hit > 100 )
			{
				self.surv_getup -= max( 0.12, amount / 180.0 );
				self.surv_getup_hit = gettime();
			}
			self setnormalhealth( max( 0.08, self.surv_getup * 0.6 ) );
			self.surv_last_health = self.health;
			continue;
		}
		before = self.surv_last_health;
		engine = amount;
		mapped = false;
		is_nade = isdefined( type ) && ( type == "MOD_GRENADE" || type == "MOD_GRENADE_SPLASH" );
		lethal_nade = is_nade && ( ( isdefined( attacker ) && attacker == self ) || amount >= 150 );
		if ( isdefined( attacker ) && isai( attacker ) && isdefined( attacker.weapon ) && ( type == "MOD_RIFLE_BULLET" || type == "MOD_PISTOL_BULLET" ) )
		{
			mw3 = mw3_hit( attacker.weapon, distance( attacker.origin, self.origin ) );
			log_line( "hit from " + int( distance( attacker.origin, self.origin ) ) + " " + attacker.weapon );
			if ( isdefined( mw3 ) )
			{
				amount = mw3;
				mapped = true;
			}
		}
		loss = amount;
		if ( lethal_nade )
			loss = self.maxhealth;
		else if ( self.surv_armor > 0 )
		{
			soak = int( min( amount, self.surv_armor ) );
			self.surv_armor -= soak;
			loss -= soak;
			if ( self.surv_armor <= 0 )
				level thread armor_broken();
		}
		self.surv_wave_damage += amount;
		self.surv_damage_taken += amount;
		left = before - loss;
		if ( loss > 0 )
			self.surv_hurt_time = gettime();
		// the engine cuts a hit at its own health: a hit that took all of it was bigger than what is left
		if ( self.health <= 1 && loss > 0 && !mapped )
			left = 0;
		if ( left > 0 )
			self set_health( left ); // the health the script counted, whatever the engine took
		if ( isdefined( self.surv_god ) )
		{
			left = before; // test aid: hits only wear the armor
			self set_health( max( 2, before ) );
		}
		if ( !isdefined( type ) )
			type = "?";
		by = "";
		if ( isdefined( attacker ) && isai( attacker ) && isdefined( attacker.weapon ) )
			by = " by " + attacker.weapon + " at " + int( distance( attacker.origin, self.origin ) ) + " of " + self.surv_attackers;
		if ( mapped )
			by += " (CoD4 " + engine + ")";
		log_line( "hit " + amount + " " + type + by + " t " + int( ( gettime() - level.surv_start_time ) / 100 ) / 10 + " armor " + self.surv_armor + " health " + int( before ) + " -> " + int( left ) );
		// death invulnerable time: the first lethal hit leaves the player at the edge for 3 s
		if ( left <= 0 && !isdefined( self.surv_god ) )
		{
			if ( !isdefined( self.surv_dit_used ) )
			{
				self.surv_dit_used = true;
				self.surv_dit_end = gettime() + 3000;
				log_line( "death invulnerable for 3 s" );
			}
			if ( gettime() < self.surv_dit_end && type != "MOD_SUICIDE" && !lethal_nade )
			{
				left = 2;
				self set_health( 2 );
			}
		}
		if ( left <= 0 && self.surv_revives > 0 )
		{
			self.surv_revives--;
			hud_update();
			self setnormalhealth( 0.6 );
			self.surv_last_health = self.health;
			self thread last_stand();
			continue;
		}
		if ( left <= 0 )
		{
			self set_health( 1 );
			level thread game_over();
			return;
		}
		self.surv_last_health = self.health;
	}
}

// MW3: the armor breaking is plain to see: the bar's label flashes red with a line by it
armor_broken()
{
	level endon( "surv_over" );
	log_line( "armor broken" );
	label = level.hud[ "armor_label" ];
	note = hud_elem( "left", "bottom", "left", 52, -214, "default", 1.4, ( 1, 0.3, 0.25 ) ); // over the armor bar
	note settext( "ARMOR BROKEN" );
	for ( i = 0; i < 6; i++ )
	{
		label.color = ( 1, 0.25, 0.2 );
		note.alpha = 1;
		wait 0.2;
		label.color = ( 0.6, 0.8, 1 );
		note.alpha = 0.3;
		wait 0.2;
	}
	note fadeovertime( 0.5 );
	note.alpha = 0;
	wait 0.5;
	note destroy();
}

// low health: a pulsing blood vignette over _gameskill's own overlay below 30 % (MW3's heavy blood near death)
low_health_think()
{
	level endon( "surv_over" );
	p = level.player;
	v = newhudelem();
	v.x = 0;
	v.y = 0;
	v.horzalign = "fullscreen";
	v.vertalign = "fullscreen";
	v.sort = 1;
	v.hidewheninmenu = true;
	v setshader( "overlay_low_health", 640, 480 );
	v.alpha = 0;
	for ( ;; )
	{
		ratio = p.health / p.maxhealth;
		if ( ratio >= 0.3 || isdefined( p.surv_downed ) )
		{
			v.alpha = 0;
			wait 0.1;
			continue;
		}
		strength = 1 - ratio / 0.3; // 0 at 30 %, 1 at nothing left
		v fadeovertime( 0.35 );
		v.alpha = 0.55 + 0.45 * strength;
		wait 0.35;
		v fadeovertime( 0.35 );
		v.alpha = 0.25 + 0.35 * strength;
		wait 0.35;
	}
}

// MW3 self-revive (laststand equipment): down on the ground with the pistol, crawling; the getup bar starts half full,
// fills slowly (faster after 3 s without a hit), each hit drains it, a kill fills it. Full: back up with the loadout.
// Empty: the run ends.
last_stand()
{
	level endon( "surv_over" );
	self.surv_downed = true;
	self.surv_downed_time = gettime();
	self.ignoreme = true;
	maps\_cod4mod_survival_armory::close_menu();
	self allowstand( false );
	self allowcrouch( false );
	self setstance( "prone" );
	self.surv_downed_weapon = self getcurrentweapon();
	saved = [];
	list = self getweaponslist();
	for ( i = 0; i < list.size; i++ )
	{
		s = spawnstruct();
		s.name = list[ i ];
		s.clip = self getweaponammoclip( list[ i ] );
		s.stock = self getweaponammostock( list[ i ] );
		saved[ saved.size ] = s;
	}
	self takeallweapons();
	pistol = level.surv.pistol;
	self giveweapon( pistol );
	self givemaxammo( pistol );
	self switchtoweapon( pistol );
	log_line( "last stand, revives left " + self.surv_revives );
	splash( "LAST STAND", "Pistol only: fight from the ground", ( 1, 0.3, 0.3 ) ); // the bar below says how to get up
	elems = [];
	elems[ 0 ] = big_elem( 118, 1.3, "Kill an enemy to get back up!", ( 1, 1, 1 ) ); // under CoD4's use prompt (70 to 100)
	elems[ 1 ] = bar_elem( 260, 330, 120, 6, ( 0, 0, 0 ), 0.6 );
	elems[ 1 ].horzalign = "center";
	elems[ 1 ].x = -60;
	elems[ 2 ] = bar_elem( 260, 330, 60, 6, ( 1, 0.2, 0.2 ), 0.9 );
	elems[ 2 ].horzalign = "center";
	elems[ 2 ].x = -60;
	for ( i = 1; i < 3; i++ )
	{
		elems[ i ].vertalign = "middle";
		elems[ i ].y = 134;
	}
	self thread last_stand_hud_clear( elems ); // gone on revive, bleed-out or the end of the run, whatever downed the player
	self.surv_getup = 0.5;
	self.surv_getup_hit = gettime();
	wait 0.8;
	self.ignoreme = false;
	revived = false;
	for ( ;; )
	{
		r = self waittill_notify_or_timeout( "surv_kill", 0.05 );
		if ( isdefined( self.surv_kill_time ) && self.surv_kill_time >= self.surv_downed_time )
		{
			revived = true;
			break;
		}
		if ( gettime() - self.surv_getup_hit > 3000 )
			self.surv_getup += 0.01;
		else
			self.surv_getup += 0.0025;
		if ( self.surv_getup >= 1 )
		{
			revived = true;
			break;
		}
		if ( self.surv_getup <= 0 )
			break;
		f = self.surv_getup;
		elems[ 2 ] setshader( "white", int( max( 1, 120 * f ) ), 6 );
		elems[ 2 ].color = ( 1, 0.4 * f, 0.4 * f );
	}
	self notify( "surv_last_stand_over" );
	if ( !revived )
	{
		log_line( "bled out" );
		level thread game_over();
		return;
	}
	self allowstand( true );
	self allowcrouch( true );
	self setstance( "stand" );
	self takeallweapons();
	for ( i = 0; i < saved.size; i++ )
	{
		self giveweapon( saved[ i ].name );
		self setweaponammoclip( saved[ i ].name, saved[ i ].clip );
		self setweaponammostock( saved[ i ].name, saved[ i ].stock );
	}
	if ( isdefined( self.surv_downed_weapon ) && self hasweapon( self.surv_downed_weapon ) )
		self switchtoweapon( self.surv_downed_weapon );
	self setnormalhealth( 1 );
	self.surv_last_health = self.health;
	self.surv_downed = undefined;
	log_line( "revived" );
	splash( "REVIVED", "", ( 0.5, 1, 0.5 ) );
	hud_update();
}

// A death the script could not stop (a scripted kill): still the Survival summary.
death_watch()
{
	level endon( "surv_over" );
	self waittill( "death" );
	level thread game_over();
}

shots_think()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		self waittill( "weapon_fired" );
		self.surv_shots++;
	}
}

// ---------------------------------------------------------------------------------
//	Money, XP and the 50 MW3 ranks (XP is paid out as money too, 1:1, like MW3)
// ---------------------------------------------------------------------------------
rank_of( xp )
{
	rank = 0;
	for ( r = 0; r < level.surv_rank_xp.size; r++ )
		if ( xp >= level.surv_rank_xp[ r ] )
			rank = r;
	return rank;
}

give_xp( amount, why )
{
	p = level.player;
	if ( amount <= 0 || level.surv_over )
		return;
	p.surv_xp += amount;
	p.surv_xp_earned += amount;
	give_cash( amount );
	rank = rank_of( p.surv_xp );
	if ( rank > p.surv_rank )
	{
		p.surv_rank_before_promotion = p.surv_rank;
		p.surv_rank = rank;
		promoted( p.surv_rank_before_promotion, rank );
		save_progress();
	}
	hud_update();
}

give_cash( amount )
{
	p = level.player;
	p.surv_cash += amount;
	p.surv_cash_earned += amount;
	if ( p.surv_cash > 999999 )
		p.surv_cash = 999999;
	cash_popup( amount );
}

save_progress()
{
	p = level.player;
	logstring( "cmd:seta cod4mod_surv_xp " + p.surv_xp );
	if ( level.surv_cleared > getdvarint( "cod4mod_surv_best_" + level.script ) )
		logstring( "cmd:seta cod4mod_surv_best_" + level.script + " " + ( level.surv_cleared ) );
}

// ---------------------------------------------------------------------------------
//	Waves (MW3 survival_wave: spawn, aggressive at 4 left, end, reward, intermission)
// ---------------------------------------------------------------------------------
waves()
{
	level endon( "surv_over" );
	intro_wait();
	level.surv_wave = 1;
	for ( ;; )
	{
		wave = level.surv_wave;
		level.surv_intermission = false;
		hud_update();
		row = maps\_cod4mod_survival_ai::wave_get( wave );
		splash( "WAVE", wave_line( wave, row ), ( 1, 0.85, 0.3 ), wave );
		maps\_cod4mod_survival_ai::wave_spawn( wave, row );
		level notify( "wave_started", wave );
		level.surv_wave_start = gettime();
		level.player.surv_wave_damage = 0;
		level.player.surv_wave_kills = 0;
		level.player.surv_wave_headshots = 0;
		level.player.surv_wave_shots = level.player.surv_shots;
		level.player.surv_wave_hits = level.player.surv_hits;
		maps\_cod4mod_survival_ai::wave_wait();
		level notify( "wave_ended", wave );
		hud_update();
		splash( "SURVIVED WAVE", "", ( 0.5, 1, 0.5 ), wave );
		level.surv_cleared = wave;
		save_progress();
		wave_reward( wave );
		level.surv_wave++;
		maps\_cod4mod_survival_armory::unlock( wave );
		intermission();
	}
}

wave_line( wave, row )
{
	if ( wave == 1 )
		return "Hostiles inbound. Hold the area.";
	if ( row.bosses_ai.size )
		return "Heavy enemy armor inbound.";
	if ( row.bosses_nonai.size && isdefined( level.surv.heli_model ) )
		return "Attack helicopters inbound.";
	return "Enemy reinforcements inbound.";
}

// Let the player move or ready up before the five-second automatic start.
intro_wait()
{
	if ( !isdefined( level.surv_intro_done ) ) // the start banner first (controls frozen meanwhile)
		level waittill_notify_or_timeout( "surv_intro_done", 8 );
	// the hint has its own line under the wave counter (the "ready" line), which the splashes below never reach
	level.hud[ "ready" ] settext( "Move, press F5 or hold [{+activate}] to start" );
	level.hud[ "ready" ].alpha = 1;
	setdvar( "cod4mod_surv_ready", "0" );
	deadline = gettime() + 5000;
	start = level.player.origin;
	held = 0;
	for ( ;; )
	{
		remove_mission_ai(); // nobody shoots before the first wave
		if ( distancesquared( start, level.player.origin ) > 64 * 64 || getdvar( "cod4mod_surv_cmd" ) == "go" || getdvarint( "cod4mod_surv_ready" ) )
			break;
		if ( level.player usebuttonpressed() && !isdefined( level.player.surv_near_armory ) && !isdefined( level.player.surv_menu ) )
			held += 0.1;
		else
			held = 0;
		if ( held >= 0.5 || ( gettime() >= deadline && !getdvarint( "cod4mod_surv_manual_start" ) ) )
			break;
		wait 0.1;
	}
	if ( getdvar( "cod4mod_surv_cmd" ) == "go" )
		setdvar( "cod4mod_surv_cmd", "" );
	log_line( "wave 1 start triggered at " + gettime() + " pos " + level.player.origin );
	level.hud[ "ready" ].alpha = 0;
	level.hud[ "ready" ] settext( "Press F5 or hold [{+activate}] to start the next wave" );
}

// MW3 reward_calculation (solo): time, wave, kills, headshots, accuracy, damage taken; shown as MW3's wave bonus list
wave_reward( wave )
{
	p = level.player;
	time = int( ( gettime() - level.surv_wave_start ) / 1000 );
	shots = p.surv_shots - p.surv_wave_shots;
	hits = p.surv_hits - p.surv_wave_hits;
	acc = 0;
	if ( shots > 0 )
		acc = int( min( 100, 100 * hits / shots ) );
	parts = [];
	parts[ 0 ] = int( 2 * max( 90 - time, 0 ) );
	parts[ 1 ] = wave * 25;
	parts[ 2 ] = p.surv_wave_kills * 10;
	parts[ 3 ] = p.surv_wave_headshots * 20;
	parts[ 4 ] = int( max( acc - 25, 0 ) ) * 3;
	parts[ 5 ] = int( max( 400 - p.surv_wave_damage * 2, 0 ) );
	total = 0;
	for ( i = 0; i < parts.size; i++ )
		total += parts[ i ];
	give_xp( total, "wave" );
	save_progress();
	p playlocalsound( "mp_level_up" );
	log_line( "wave " + wave + " reward " + total + " time " + time + " kills " + p.surv_wave_kills + " acc " + acc + " damage " + p.surv_wave_damage );
	log_line( "wave bonus table starts at " + gettime() );
	wait 0.3; // MW3's list ticks in fast: the whole table in about a second, a short hold, then a fade
	names = strtok( "Time bonus,Wave bonus,Kills,Headshots,Accuracy,Damage taken", "," );
	panel = [];
	// right of the middle, beside the wave-end splash (which sits on the centre line) and clear of the crosshair
	back = hud_bar( "center", "middle", 104, -84, 200, 168, ( 0, 0, 0 ), 0.55 );
	panel[ panel.size ] = back;
	head = big_elem( -150, 1.3, "Wave bonus", ( 1, 0.82, 0.35 ) );
	head.x = 204;
	panel[ panel.size ] = head;
	for ( i = 0; i < names.size; i++ )
	{
		y = -128 + i * 18;
		l = hud_elem( "center", "middle", "left", 112, y, "default", 1.25, ( 0.85, 0.85, 0.85 ) );
		l settext( names[ i ] );
		v = hud_elem( "center", "middle", "right", 296, y, "default", 1.25, ( 0.55, 1, 0.55 ) );
		v.label = &"SCRIPT_PLUS";
		v setvalue( parts[ i ] );
		l.sort = 26;
		v.sort = 26;
		panel[ panel.size ] = l;
		panel[ panel.size ] = v;
		l.alpha = 0;
		v.alpha = 0;
		l fadeovertime( 0.12 );
		v fadeovertime( 0.12 );
		l.alpha = 1;
		v.alpha = 1;
		wait 0.08;
	}
	t = hud_elem( "center", "middle", "left", 112, -16, "objective", 1.4, ( 1, 1, 1 ) );
	t settext( "Total" );
	v = hud_elem( "center", "middle", "right", 296, -16, "objective", 1.4, ( 0.55, 1, 0.55 ) );
	v.label = &"SCRIPT_PLUS";
	v setvalue( total );
	t.sort = 26;
	v.sort = 26;
	panel[ panel.size ] = t;
	panel[ panel.size ] = v;
	log_line( "wave bonus table full at " + gettime() );
	wait 3.7;
	for ( i = 0; i < panel.size; i++ )
	{
		panel[ i ] fadeovertime( 0.4 );
		panel[ i ].alpha = 0;
	}
	wait 0.4;
	for ( i = 0; i < panel.size; i++ )
		panel[ i ] destroy();
}

// MW3: 30 s between waves; holding Use (away from an armory) is the ready-up that skips to the last 5 s.
intermission()
{
	level endon( "surv_over" );
	level.surv_intermission = true;
	total = 30;
	if ( getdvarint( "cod4mod_surv_fast" ) )
		total = 8;
	end = gettime() + total * 1000;
	level.hud[ "timer" ].alpha = 1;
	level.hud[ "ready" ].alpha = 1;
	setdvar( "cod4mod_surv_ready", "0" ); // the d3d9.dll sets it on F5 (MW3's ready-up key on PC)
	held = 0;
	shown = -1;
	while ( gettime() < end )
	{
		secs = int( ( end - gettime() + 999 ) / 1000 );
		if ( secs != shown )
		{
			shown = secs;
			level.hud[ "timer" ] settext( "Next wave in " + secs );
			if ( secs <= 5 && secs >= 1 )
				level.player playlocalsound( "ui_pulse_text_type" );
		}
		if ( level.player usebuttonpressed() && !isdefined( level.player.surv_near_armory ) && !isdefined( level.player.surv_menu ) )
			held += 0.05;
		else
			held = 0;
		if ( ( held >= 1 || getdvar( "cod4mod_surv_cmd" ) == "ready" || getdvarint( "cod4mod_surv_ready" ) ) && end - gettime() > 5500 )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			setdvar( "cod4mod_surv_ready", "0" );
			end = gettime() + 5000;
			level.hud[ "ready" ].alpha = 0;
			log_line( "ready up" );
		}
		wait 0.05;
	}
	level.hud[ "timer" ].alpha = 0;
	level.hud[ "ready" ].alpha = 0;
}

// ---------------------------------------------------------------------------------
//	End of the run: MW3's summary (performance, rewards, rank), then play again (hold Use) or the main menu
// ---------------------------------------------------------------------------------
game_over()
{
	if ( level.surv_over )
		return;
	level.surv_over = true;
	level notify( "surv_over" );
	p = level.player;
	p enableinvulnerability();
	p freezecontrols( true );
	p disableweapons();
	maps\_cod4mod_survival_ai::stop_all();
	maps\_cod4mod_survival_armory::close_menu();
	maps\_cod4mod_survival_armory::hint( "" );
	waves = level.surv_cleared;
	if ( waves < 0 )
		waves = 0;
	best = getdvarint( "cod4mod_surv_best_" + level.script );
	save_progress();
	log_line( "game over waves " + waves + " kills " + p.surv_kills + " headshots " + p.surv_headshots + " cash " + p.surv_cash_earned + " xp " + p.surv_xp_earned );
	time = int( ( gettime() - level.surv_start_time ) / 1000 );
	acc = 0;
	if ( p.surv_shots > 0 )
		acc = int( min( 100, 100 * p.surv_hits / p.surv_shots ) );
	hud_hide();
	setslowmotion( 1, 0.35, 0.8 );
	p playlocalsound( "ui_pulse_text_delete" );

	elems = [];
	back = newhudelem();
	back.x = 0;
	back.y = 0;
	back.horzalign = "fullscreen";
	back.vertalign = "fullscreen";
	back.foreground = true;
	back.sort = 20;
	back setshader( "black", 640, 480 );
	back.alpha = 0;
	back fadeovertime( 0.8 );
	back.alpha = 0.85;
	elems[ elems.size ] = back;
	gold = ( 1, 0.82, 0.35 );
	title = big_elem( -174, 2.2, "SURVIVAL OVER", ( 1, 0.38, 0.3 ) );
	title.alpha = 0;
	title fadeovertime( 0.5 );
	title.alpha = 1;
	elems[ elems.size ] = title;
	divider = hud_bar( "center", "middle", -250, -152, 500, 2, gold, 0.85 );
	divider.sort = 25;
	elems[ elems.size ] = divider;
	wtxt = big_elem( -136, 1.5, "Waves survived: " + waves, gold );
	wtxt.alpha = 0;
	wtxt fadeovertime( 0.4 );
	wtxt.alpha = 1;
	elems[ elems.size ] = wtxt;
	note = "";
	if ( waves > best )
		note = "New best on " + level.surv.title + "!";
	else
		note = "Best on " + level.surv.title + ": wave " + best;
	ntxt = big_elem( -114, 1.1, note, ( 0.85, 0.85, 0.85 ) );
	ntxt.alpha = 0;
	ntxt fadeovertime( 0.4 );
	ntxt.alpha = 1;
	elems[ elems.size ] = ntxt;
	wait 0.45;
	setslowmotion( 0.35, 1, 0.5 );
	if ( waves > best )
		p playlocalsound( "mp_level_up" );
	// two columns, as MW3's summary: performance and rewards
	sections = [];
	sections[ 0 ] = strtok( "Kills,Headshots,Accuracy (percent),Damage taken,Time (seconds)", "," );
	sections[ 1 ] = strtok( "Money earned,XP earned,Rank", "," );
	values = [];
	values[ 0 ] = [];
	values[ 0 ][ 0 ] = p.surv_kills;
	values[ 0 ][ 1 ] = p.surv_headshots;
	values[ 0 ][ 2 ] = acc;
	values[ 0 ][ 3 ] = p.surv_damage_taken;
	values[ 0 ][ 4 ] = time;
	values[ 1 ] = [];
	values[ 1 ][ 0 ] = p.surv_cash_earned;
	values[ 1 ][ 1 ] = p.surv_xp_earned;
	values[ 1 ][ 2 ] = p.surv_rank + 1;
	heads = strtok( "PERFORMANCE,REWARDS", "," );
	for ( c = 0; c < 2; c++ )
	{
		x = -250 + c * 270;
		h = hud_elem( "center", "middle", "left", x, -84, "objective", 1.2, gold );
		h settext( heads[ c ] );
		h.sort = 25;
		elems[ elems.size ] = h;
		line = hud_bar( "center", "middle", x, -72, 230, 1, gold, 0.7 );
		line.sort = 25;
		elems[ elems.size ] = line;
		for ( i = 0; i < sections[ c ].size; i++ )
		{
			y = -56 + i * 20;
			l = hud_elem( "center", "middle", "left", x, y, "default", 1.3, ( 0.8, 0.8, 0.8 ) );
			l settext( sections[ c ][ i ] );
			l.alpha = 0;
			l fadeovertime( 0.25 );
			l.alpha = 1;
			r = hud_elem( "center", "middle", "right", x + 230, y, "default", 1.3, ( 1, 1, 1 ) );
			r setvalue( values[ c ][ i ] );
			r.alpha = 0;
			r fadeovertime( 0.25 );
			r.alpha = 1;
			l.sort = 25;
			r.sort = 25;
			elems[ elems.size ] = l;
			elems[ elems.size ] = r;
			p playlocalsound( "ui_pulse_text_type" );
			wait 0.12;
		}
	}
	// the rank: insignia, name, XP bar to the next rank
	icon = hud_elem( "center", "middle", "left", 20, 20, "default", 1, ( 1, 1, 1 ) );
	icon setshader( maps\_cod4mod_survival_tables::rank_icon( p.surv_rank ), 32, 32 );
	icon.sort = 25;
	name = hud_elem( "center", "middle", "left", 58, 12, "default", 1.3, gold );
	name settext( maps\_cod4mod_survival_tables::rank_name( p.surv_rank ) );
	name.sort = 25;
	xb = hud_bar( "center", "middle", 58, 26, 192, 5, ( 0, 0, 0 ), 0.7 );
	xf = hud_bar( "center", "middle", 58, 26, int( max( 1, 192 * xp_fraction() ) ), 5, gold, 0.95 );
	xb.sort = 25;
	xf.sort = 26;
	elems[ elems.size ] = icon;
	elems[ elems.size ] = name;
	elems[ elems.size ] = xb;
	elems[ elems.size ] = xf;
	// MW3's end screen at once: the summary with two buttons under it, Play Again and Main Menu (mouse, arrows and Enter;
	// Esc is Main Menu). The d3d9.dll puts them in the pause menu.
	for ( i = 0; i < elems.size; i++ )
		elems[ i ].hidewheninmenu = false;
	logstring( "endmenu" );
	p openmenu( "pausedmenu" );
	log_line( "end menu" );
}

// ---------------------------------------------------------------------------------
//	HUD: MW3 Survival's layout in CoD4's look. Wave and enemies left at the top, money, rank and XP at the bottom left
//	with the armor over them, the self-revive by the ammo (bottom right), kill money by the crosshair. The minimap is
//	CoD4 multiplayer's, top left (the d3d9.dll draws the compass menu that way in Survival).
// ---------------------------------------------------------------------------------
hud_elem( horz, vert, alignx, x, y, font, scale, color )
{
	e = newhudelem();
	e.horzalign = horz;
	e.vertalign = vert;
	e.alignx = alignx;
	e.aligny = "middle";
	e.x = x;
	e.y = y;
	e.font = font;
	e.fontscale = scale;
	e.color = color;
	e.sort = 5;
	e.foreground = true;
	e.hidewheninmenu = true;
	return e;
}

hud_bar( horz, vert, x, y, w, h, color, alpha )
{
	e = hud_elem( horz, vert, "left", x, y, "default", 1, color );
	e.alpha = alpha;
	e.sort = 4;
	e setshader( "white", w, h );
	return e;
}

text_elem( align, x, y, scale, text, color )
{
	e = hud_elem( "left", "top", tolower( align ), x, y, "default", scale, color );
	if ( text != "" )
		e settext( text );
	return e;
}

big_elem( y, scale, text, color )
{
	e = hud_elem( "center", "middle", "center", 0, y, "objective", scale, color );
	e.sort = 25;
	if ( text != "" )
		e settext( text );
	return e;
}

bar_elem( x, y, w, h, color, alpha )
{
	return hud_bar( "left", "top", x, y, w, h, color, alpha );
}

hud_init()
{
	level.hud = [];
	gold = ( 1, 0.82, 0.35 );
	// each line is one centred text ("WAVE 3", not a label and a number side by side, which sat off the middle)
	level.hud[ "wave" ] = hud_elem( "center", "top", "center", 0, 16, "objective", 1.6, gold );
	level.hud[ "left" ] = hud_elem( "center", "top", "center", 0, 36, "default", 1.5, ( 0.85, 0.85, 0.85 ) );
	level.hud[ "timer" ] = hud_elem( "center", "top", "center", 0, 56, "default", 1.5, gold );
	level.hud[ "timer" ].alpha = 0;
	level.hud[ "ready" ] = hud_elem( "center", "top", "center", 0, 74, "default", 1.3, ( 0.8, 0.8, 0.8 ) );
	level.hud[ "ready" ] settext( "Press F5 or hold [{+activate}] to start the next wave" );
	level.hud[ "ready" ].alpha = 0;
	// bottom left, clear of CoD4's own HUD there: the action slots (grenade launcher / shotgun attachment, C4, claymore,
	// night vision; x 4-32, up to 138 from the bottom), the stance figure (x 90-170, the bottom 70) and the sprint meter
	// above CoD4's dpad slots (left, bottom -138 to -8), whose GL and C4 icons and counts reach x 64
	level.hud[ "armor_label" ] = hud_elem( "left", "bottom", "left", 8, -198, "default", 1.4, ( 0.6, 0.8, 1 ) );
	level.hud[ "armor_label" ] settext( "Armor" );
	level.hud[ "armor_back" ] = hud_bar( "left", "bottom", 52, -198, 108, 6, ( 0, 0, 0 ), 0.6 );
	level.hud[ "armor_bar" ] = hud_bar( "left", "bottom", 52, -198, 108, 6, ( 0.5, 0.75, 1 ), 0.9 );
	level.hud[ "cash_label" ] = hud_elem( "left", "bottom", "left", 8, -178, "objective", 1.5, ( 0.55, 1, 0.55 ) );
	level.hud[ "cash_label" ] settext( "$" );
	level.hud[ "cash" ] = hud_elem( "left", "bottom", "left", 22, -178, "objective", 1.5, ( 0.55, 1, 0.55 ) );
	level.hud[ "rank_icon" ] = hud_elem( "left", "bottom", "left", 8, -155, "default", 1, ( 1, 1, 1 ) );
	level.hud[ "rank" ] = hud_elem( "left", "bottom", "left", 38, -162, "default", 1.4, gold );
	level.hud[ "xp_back" ] = hud_bar( "left", "bottom", 38, -149, 116, 4, ( 0, 0, 0 ), 0.6 );
	level.hud[ "xp_bar" ] = hud_bar( "left", "bottom", 38, -149, 1, 4, gold, 0.9 );
	level.hud[ "revives" ] = hud_elem( "right", "bottom", "right", -12, -86, "default", 1.4, ( 0.6, 1, 0.75 ) ); // MW3's perk text green: nothing wrong
	level.hud[ "revives" ] settext( "Self-revive ready" );
	level.hud[ "revive_icon" ] = hud_elem( "right", "bottom", "right", -12, -106, "default", 1, ( 1, 1, 1 ) );
	level.hud[ "revive_icon" ] setshader( "specialty_pistoldeath", 20, 20 ); // CoD4's Last Stand perk icon
	level.hud[ "streak" ] = hud_elem( "right", "bottom", "right", -14, -74, "objective", 1.25, gold );
	level.hud[ "streak" ].alpha = 0;
	level.hud[ "popup" ] = hud_elem( "center", "middle", "left", 26, -18, "objective", 1.2, ( 0.55, 1, 0.55 ) );
	level.hud[ "popup" ].label = &"SCRIPT_PLUS";
	level.hud[ "popup" ].alpha = 0;
	level.hud[ "hitmarker" ] = hud_elem( "center", "middle", "center", 0, 0, "default", 1, ( 1, 1, 1 ) );
	level.hud[ "hitmarker" ].alpha = 0;
	level.hud[ "hitmarker" ] setshader( "damage_feedback", 24, 48 );
	level.surv_hud_rank = -1;
	level.surv_splash_queue = [];
	level thread splash_think();
	level thread hud_think();
	level thread minimap_dots();
	level thread low_health_think();
	level thread last_enemies();
	hud_update();
}

hud_hide()
{
	keys = getarraykeys( level.hud );
	for ( i = 0; i < keys.size; i++ )
		level.hud[ keys[ i ] ].alpha = 0;
}

hud_think()
{
	level endon( "surv_over" );
	last = -1;
	for ( ;; )
	{
		a = level.player.surv_armor;
		if ( a != last )
		{
			max_armor = 250;
	if ( isdefined( level.player.surv_max_armor ) && level.player.surv_max_armor > 250 )
		max_armor = level.player.surv_max_armor;
	level.hud[ "armor_bar" ] setshader( "white", int( max( 1, 108 * a / max_armor ) ), 6 );
			alpha = 1;
			if ( a <= 0 )
				alpha = 0.35;
			level.hud[ "armor_bar" ].alpha = alpha * 0.9 * ( a > 0 );
			level.hud[ "armor_label" ].alpha = alpha;
			last = a;
		}
		left = int( max( level.surv_left, 0 ) );
		if ( !isdefined( level.surv_hud_left ) || level.surv_hud_left != left )
		{
			level.surv_hud_left = left;
			level.hud[ "left" ] settext( "Enemies " + left );
		}
		wait 0.25;
	}
}

// The minimap's markers: a red dot for each enemy that fired in the last 2 s (multiplayer's and MW3's rule), the open
// armories and the helicopters, these two kept on the edge when far (as multiplayer's objectives). The d3d9.dll draws them
// in the compass menu (HUD elements would be under the map); single player's own enemy layer stays empty and its objectives
// would bring lines and distance labels with them.
minimap_dots()
{
	level endon( "surv_over" );
	tick = 0;
	for ( ;; )
	{
		wait 0.1;
		p = level.player;
		s = "mmw"; // world positions: the d3d9.dll places them on the minimap every frame from the current view
		if ( isdefined( level.surv_armories ) )
			for ( i = 0; i < level.surv_armories.size; i++ )
				s += minimap_world( "a" + i, level.surv_armories[ i ].origin ); // always, locked ones too (on the edge when far)
		if ( isdefined( level.surv_heli_list ) )
			for ( i = 0; i < level.surv_heli_list.size; i++ )
				if ( isdefined( level.surv_heli_list[ i ] ) && level.surv_heli_list[ i ].health > 0 )
					s += minimap_world( "h", level.surv_heli_list[ i ].origin );
		ai = maps\_cod4mod_survival_ai::alive_enemies();
		eye = p geteye();
		shown = 0;
		for ( i = 0; i < ai.size; i++ )
		{
			e = ai[ i ];
			// on the map for 3 s after firing, within 1600 units, in sight within 3000, or when 6 or fewer remain
			dist = distance( e.origin, p.origin );
			if ( ai.size <= 6 || dist < 1600 )
				e.surv_mm_seen = gettime();
			else if ( isdefined( e.a ) && isdefined( e.a.lastShootTime ) && gettime() - e.a.lastShootTime < 1500 )
				e.surv_mm_seen = gettime();
			else if ( dist < 3000 && ( i + tick ) % 3 == 0 && sighttracepassed( eye, e.origin + ( 0, 0, 48 ), false, e ) )
				e.surv_mm_seen = gettime();
			if ( isdefined( e.surv_mm_seen ) && gettime() - e.surv_mm_seen < 3000 )
			{
				s += minimap_world( "d", e.origin );
				shown++;
			}
		}
		tick++;
		if ( tick % 30 == 0 )
			log_line( "minimap enemies " + shown + " of " + ai.size + " alive" );
		logstring( s );
	}
}

// one marker at the world point pos: " kind x y" (the DLL keeps far ones on the minimap's edge)
// MW3 marks the last enemies of a wave: a red kill waypoint over each, seen through walls, when 3 or fewer are left
last_enemies()
{
	// the distance under each shown armory icon (MW3): the d3d9.dll draws it every frame from the current view (no markers over
	// the last enemies: the minimap's dots show them)
	level endon( "surv_over" );
	for ( ;; )
	{
		wait 0.05;
		s = "mml";
		for ( i = 0; isdefined( level.surv_armories ) && i < level.surv_armories.size; i++ )
			if ( level.surv_armories[ i ].surv_way.alpha > 0 )
				s += world_point( level.surv_armories[ i ].origin + ( 0, 0, 64 ) );
		logstring( s );
	}
}

world_point( pos )
{
	return " " + int( pos[ 0 ] ) + " " + int( pos[ 1 ] ) + " " + int( pos[ 2 ] );
}

minimap_world( kind, pos )
{
	return " " + kind + " " + int( pos[ 0 ] ) + " " + int( pos[ 1 ] );
}

xp_fraction()
{
	p = level.player;
	rank = p.surv_rank;
	if ( rank + 1 >= level.surv_rank_xp.size )
		return 1;
	low = level.surv_rank_xp[ rank ];
	high = level.surv_rank_xp[ rank + 1 ];
	return min( 1, ( p.surv_xp - low ) / ( high - low ) );
}

hud_update()
{
	p = level.player;
	wave = int( max( level.surv_wave, 1 ) );
	if ( !isdefined( level.surv_hud_wave ) || level.surv_hud_wave != wave )
	{
		level.surv_hud_wave = wave;
		level.hud[ "wave" ] settext( "WAVE " + wave );
	}
	level.hud[ "cash" ] setvalue( p.surv_cash );
	alpha = 0;
	if ( p.surv_revives > 0 )
		alpha = 1;
	level.hud[ "revives" ].alpha = alpha;
	level.hud[ "revive_icon" ].alpha = alpha;
	rank = p.surv_rank;
	if ( level.surv_hud_rank != rank )
	{
		level.surv_hud_rank = rank;
		level.hud[ "rank" ] settext( "Rank " + ( rank + 1 ) + "  " + maps\_cod4mod_survival_tables::rank_name( rank ) );
		level.hud[ "rank_icon" ] setshader( maps\_cod4mod_survival_tables::rank_icon( rank ), 24, 24 );
	}
	level.hud[ "xp_bar" ] setshader( "white", int( max( 1, 116 * xp_fraction() ) ), 4 );
	if ( isdefined( p.surv_streak_name ) && p.surv_streak_name != "" )
	{
		level.hud[ "streak" ] settext( "[6] " + p.surv_streak_name );
		level.hud[ "streak" ].alpha = 1;
	}
	else
		level.hud[ "streak" ].alpha = 0;
}

// MW3: the money a kill pays, by the crosshair, adding up while kills come quickly
cash_popup( amount )
{
	level notify( "cash_popup" );
	level endon( "cash_popup" );
	if ( !isdefined( level.surv_popup_total ) )
		level.surv_popup_total = 0;
	level.surv_popup_total += amount;
	e = level.hud[ "popup" ];
	e setvalue( level.surv_popup_total );
	e.alpha = 1;
	e.y = -18;
	hud_update();
	wait 1;
	e moveovertime( 0.6 );
	e.y = -38;
	e fadeovertime( 0.6 );
	e.alpha = 0;
	wait 0.6;
	level.surv_popup_total = 0;
}

// MW3's hit marker: the crosshair marker and its tick on every hit that lands
hitmarker()
{
	e = level.hud[ "hitmarker" ];
	e.alpha = 1;
	e fadeovertime( 0.5 );
	e.alpha = 0;
	if ( !isdefined( level.surv_hit_sound ) || gettime() - level.surv_hit_sound > 50 )
	{
		level.surv_hit_sound = gettime();
		level.player playlocalsound( "SP_hit_alert" );
	}
}

// Splashes: one at a time, title and a line (MW3 wave start / end / promotion / boss splashes)
splash( title, line, color, value )
{
	s = spawnstruct();
	s.value = value;
	s.title = title;
	s.line = line;
	s.color = color;
	level.surv_splash_queue[ level.surv_splash_queue.size ] = s;
	level notify( "surv_splash" );
}

splash_think()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		if ( !level.surv_splash_queue.size )
			level waittill( "surv_splash" );
		if ( !isdefined( level.surv_intro_done ) ) // not over the start banner
			level waittill_notify_or_timeout( "surv_intro_done", 8 );
		s = level.surv_splash_queue[ 0 ];
		rest = [];
		for ( i = 1; i < level.surv_splash_queue.size; i++ )
			rest[ rest.size ] = level.surv_splash_queue[ i ];
		level.surv_splash_queue = rest;
		title = s.title;
		if ( isdefined( s.value ) )
			title += " " + s.value;
		// one slot (one splash at a time, from the queue), from 126 above the middle down: clear of the top lines (wave,
		// enemies, timer, and the "ready" hint at 74 from the top)
		t = big_elem( -88, 2, title, s.color ); // one centred text, the value with it
		v = undefined;
		l = undefined;
		u = undefined;
		icon = undefined;
		if ( s.line != "" )
			l = big_elem( -64, 1.2, s.line, ( 1, 1, 1 ) );
		if ( isdefined( s.sound ) )
			level.player playlocalsound( s.sound );
		if ( isdefined( s.icon ) )
		{
			// the insignia drops in from twice its size above the title, the texts slide in from below
			icon = hud_elem( "center", "middle", "center", 0, -126, "default", 1, ( 1, 1, 1 ) );
			icon.sort = 25;
			icon.alpha = 0;
			icon setshader( s.icon, 96, 96 );
			icon scaleovertime( 0.35, 48, 48 );
			icon fadeovertime( 0.35 );
			icon.alpha = 1;
			t.y = -74;
			t moveovertime( 0.3 );
			t.y = -88;
			if ( isdefined( s.unlock ) && s.unlock != "" )
				u = big_elem( -46, 1.1, s.unlock, ( 0.6, 1, 0.75 ) );
		}
		if ( isdefined( u ) )
		{
			u.alpha = 0;
			u fadeovertime( 0.5 );
			u.alpha = 1;
		}
		// fade in and out (a typewriter's partial text sits off the middle: centred texts are placed by their whole width)
		t.alpha = 0;
		t fadeovertime( 0.25 );
		t.alpha = 1;
		if ( isdefined( l ) )
		{
			l.alpha = 0;
			l fadeovertime( 0.25 );
			l.alpha = 1;
		}
		hold = 2.8;
		if ( isdefined( icon ) )
			hold = 3.6;
		wait hold;
		t fadeovertime( 0.4 );
		t.alpha = 0;
		if ( isdefined( icon ) )
		{
			icon fadeovertime( 0.4 );
			icon.alpha = 0;
		}
		if ( isdefined( u ) )
		{
			u fadeovertime( 0.4 );
			u.alpha = 0;
		}
		if ( isdefined( l ) )
		{
			l fadeovertime( 0.4 );
			l.alpha = 0;
		}
		wait 0.4;
		t destroy();
		if ( isdefined( v ) )
			v destroy();
		if ( isdefined( l ) )
			l destroy();
		if ( isdefined( u ) )
			u destroy();
		if ( isdefined( icon ) )
			icon destroy();
	}
}

// The intro screen (_introscreen.gsc main() calls this in Survival)
intro()
{
	wait 0.05;
	// no moving, firing or armory while the banner is up (Play Again and Restart load the level again: the same)
	level.player freezecontrols( true );
	log_line( "intro freeze at " + gettime() + " pos " + level.player.origin );
	black = newhudelem();
	black.horzalign = "fullscreen";
	black.vertalign = "fullscreen";
	black.foreground = true;
	black.sort = 30;
	black setshader( "black", 640, 480 );
	title = big_elem( -20, 2.2, "SURVIVAL", ( 1, 0.85, 0.3 ) );
	title.sort = 31;
	line = big_elem( 12, 1.4, level.surv.title + "  -  Tier " + level.surv.tier, ( 1, 1, 1 ) );
	line.sort = 31;
	wait 1; // the loading screen showed the map already
	black fadeovertime( 1.5 );
	black.alpha = 0;
	title fadeovertime( 1.5 );
	title.alpha = 0;
	line fadeovertime( 1.5 );
	line.alpha = 0;
	wait 0.05;
	level notify( "finished final intro screen fadein" );
	wait 0.05;
	level notify( "starting final intro screen fadeout" );
	wait 0.05;
	level notify( "controls_active" );
	wait 0.05;
	flag_set( "introscreen_complete" );
	wait 1.35; // the fade (1.5 s from its start) is over
	level.player freezecontrols( false );
	level.surv_intro_done = true;
	level notify( "surv_intro_done" );
	log_line( "intro unfreeze at " + gettime() + " pos " + level.player.origin );
	black destroy();
	title destroy();
	line destroy();
}

// ---------------------------------------------------------------------------------
//	Test aids: log lines (test DLL only) and console commands through dvar cod4mod_surv_cmd
// ---------------------------------------------------------------------------------
log_line( text )
{
	logstring( "surv " + text );
}

test_log()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		wait 10;
		p = level.player;
		near = 999999;
		ai = getaiarray( "axis" );
		dirs = ""; // compass sector of each enemy within 700 units: they should come from several sides
		sectors = strtok( "E NE N NW W SW S SE", " " );
		for ( i = 0; i < ai.size; i++ )
		{
			d = distance( ai[ i ].origin, p.origin );
			near = min( near, d );
			if ( d < 700 )
				dirs += " " + sectors[ int( ( vectortoangles( ai[ i ].origin - p.origin )[ 1 ] + 22.5 ) / 45 ) % 8 ];
		}
		log_line( "t " + int( ( gettime() - level.surv_start_time ) / 1000 ) + " wave " + level.surv_wave + " left " + level.surv_left + " alive " + ai.size + " nearest " + int( near ) + " health " + int( health_points( p.health ) ) + " armor " + p.surv_armor + " cash " + p.surv_cash + " xp " + p.surv_xp + " kills " + p.surv_kills + " pos " + p.origin + " dirs" + dirs );
	}
}

test_aim()
{
	level notify( "surv_aim_off" );
	level endon( "surv_aim_off" );
	level endon( "surv_over" );
	p = level.player;
	for ( ;; )
	{
		wait 0.05;
		ai = maps\_cod4mod_survival_ai::alive_enemies();
		best = undefined;
		for ( i = 0; i < ai.size; i++ )
		{
			if ( !sighttracepassed( p geteye(), ai[ i ] geteye(), false, ai[ i ] ) )
				continue;
			if ( !isdefined( best ) || distancesquared( ai[ i ].origin, p.origin ) < distancesquared( best.origin, p.origin ) )
				best = ai[ i ];
		}
		if ( isdefined( best ) )
			p setplayerangles( vectortoangles( best geteye() - ( 0, 0, 6 ) - p geteye() ) );
	}
}

test_commands()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		wait 0.1;
		c = getdvar( "cod4mod_surv_cmd" );
		if ( c == "" || c == "go" || c == "ready" || c == "again" )
			continue;
		setdvar( "cod4mod_surv_cmd", "" );
		a = strtok( c, " " );
		log_line( "cmd " + c );
		switch ( a[ 0 ] )
		{
			case "killall":
				maps\_cod4mod_survival_ai::kill_all();
				break;
			case "cash":
				// test money and XP are not earned in play: keep them out of the summary
				give_cash( int( a[ 1 ] ) );
				level.player.surv_cash_earned -= int( a[ 1 ] );
				break;
			case "xp":
				give_xp( int( a[ 1 ] ), "test" );
				level.player.surv_xp_earned -= int( a[ 1 ] );
				level.player.surv_cash_earned -= int( a[ 1 ] );
				break;
			case "lookheli":
				maps\_cod4mod_survival_ai::look_heli();
				break;
			case "shootheli":
				maps\_cod4mod_survival_ai::shoot_heli();
				break;
			case "hurt":
				level.player dodamage( int( a[ 1 ] ), level.player.origin + ( 200, 0, 40 ) ); // the engine scales it by player_damageMultiplier
				level.player thread health_trace();
				break;
			case "turn": // test: a 90 degree turn in one frame (the DLL logs when the minimap follows)
				a = level.player getplayerangles();
				level.player setplayerangles( ( a[ 0 ], a[ 1 ] + 90, 0 ) );
				logstring( "mmturn" );
				log_line( "turn from " + a[ 1 ] + " at " + level.player.origin );
				break;
			case "health": // test: no armor and N health (a dog's takedown without waiting through the armor)
				level.player.surv_armor = 0;
				level.player set_health( int( a[ 1 ] ) );
				level.player.surv_hurt_time = gettime(); // no regen right away
				level.player.surv_last_health = level.player.health;
				hud_update();
				break;
			case "dog": // test: a dog from the level's dog spawners 250 units in front of the player
				f = anglestoforward( ( 0, level.player getplayerangles()[ 1 ], 0 ) );
				d = maps\_cod4mod_survival_ai::spawn_guy( "dog", level.player.origin + vector_multiply( f, 250 ) );
				if ( isdefined( d ) )
					d thread maps\_cod4mod_survival_ai::setup_enemy( "dog" );
				log_line( "test dog " + isdefined( d ) );
				break;
			case "face": // test: the view to the nearest enemy (its KILL marker in sight)
				ai = maps\_cod4mod_survival_ai::alive_enemies();
				if ( ai.size > 0 )
				{
					e = getclosest( level.player.origin, ai );
					level.player setplayerangles( vectortoangles( e.origin + ( 0, 0, 40 ) - level.player geteye() ) );
				}
				break;
			case "killbut": // test: kill enemies until at most N are left in the wave (the KILL markers show)
				level thread test_kill_but( int( a[ 1 ] ) );
				break;
			case "dropgun": // test: a weapon to pick up in front of the player (the game's swap prompt)
				yaw = level.player getplayerangles()[ 1 ] + 180; // behind: in front is the station
				gun = spawn( "weapon_" + a[ 1 ], level.player.origin + vector_multiply( anglestoforward( ( 0, yaw, 0 ) ), 40 ) + ( 0, 0, 4 ) );
				level.player setplayerangles( ( 50, yaw, 0 ) );
				break;
			case "ctrace": // test: how far a player traced in from 8 sides gets to each station's middle (0: no collision)
				for ( i = 0; i < level.surv_armories.size; i++ )
				{
					c = level.surv_armories[ i ].origin;
					s = "station " + i + " stops at:";
					for ( k = 0; k < 8; k++ )
					{
						dir = anglestoforward( ( 0, k * 45, 0 ) );
						end = playerphysicstrace( c + vector_multiply( dir, 90 ) + ( 0, 0, 12 ), c + ( 0, 0, 12 ) );
						s += " " + int( length( ( end[ 0 ] - c[ 0 ], end[ 1 ] - c[ 1 ], 0 ) ) );
					}
					log_line( s );
				}
				break;
			case "cdist": // test: how close the player stands to each armory station (collision check)
				s = "station distances:";
				for ( i = 0; i < level.surv_armories.size; i++ )
				{
					d = level.player.origin - level.surv_armories[ i ].origin;
					s += " " + int( length( ( d[ 0 ], d[ 1 ], 0 ) ) );
				}
				log_line( s );
				break;
			case "menutest": // test: does the script run while a menu is open?
				level.player openmenu( "pausedmenu" );
				for ( i = 0; i < 6; i++ )
				{
					log_line( "menu tick " + gettime() + " paused " + getdvar( "cl_paused" ) );
					wait 0.5;
				}
				level.player closemenu();
				break;
			case "move":
				level.player thread speed_trace( int( a[ 1 ] ) );
				break;
			case "revives":
				level.player.surv_revives = int( a[ 1 ] );
				hud_update();
				break;
			case "warp":
				maps\_cod4mod_survival_armory::warp( int( a[ 1 ] ) );
				break;
			case "buy":
				maps\_cod4mod_survival_armory::test_buy( int( a[ 1 ] ) );
				break;
			case "die":
				level.player.surv_god = undefined;
				level.player.surv_armor = 0;
				level.player.surv_dit_used = true; // no death invulnerable time
				level.player.surv_dit_end = 0;
				level.player dodamage( 100000, level.player.origin ); // the engine scales script damage down
				break;
			case "wave":
				level.surv_wave = int( a[ 1 ] ) - 1; // the next wave after the current one
				break;
			case "god":
				level.player.surv_god = true;
				break;
			case "aim": // test aid: the view follows the nearest enemy in sight (with +attack the player fights)
				level thread test_aim();
				break;
			case "aimoff":
				level notify( "surv_aim_off" );
				break;
			case "near":
				maps\_cod4mod_survival_ai::pull_near();
				break;
		}
	}
}

test_kill_but( n )
{
	for ( t = 0; t < 200 && level.surv_left > n; t++ )
	{
		ai = maps\_cod4mod_survival_ai::alive_enemies();
		if ( ai.size > 0 && level.surv_left > n )
			ai[ 0 ] dodamage( ai[ 0 ].health + 100000, ai[ 0 ].origin );
		wait 0.2;
	}
	log_line( "killbut left " + level.surv_left );
}

last_stand_hud_clear( elems )
{
	self thread last_stand_over_on_end();
	self waittill( "surv_last_stand_over" );
	for ( i = 0; i < elems.size; i++ )
		if ( isdefined( elems[ i ] ) )
			elems[ i ] destroy();
}

// MW3 / CoD4 MP rank-up: the new insignia large, "PROMOTED" and the rank, a chime, and what the rank opens (a tier, armory items)
promoted( old, rank )
{
	unlocks = [];
	tiers = [];
	tiers[ 7 ] = 2; // a tier opens at rank 1 / 7 / 14 / 24 (the main menu)
	tiers[ 14 ] = 3;
	tiers[ 24 ] = 4;
	names = "";
	for ( r = old + 1; r <= rank; r++ )
	{
		if ( isdefined( tiers[ r + 1 ] ) )
			unlocks[ unlocks.size ] = "Tier " + tiers[ r + 1 ] + " maps unlocked";
		for ( a = 0; isdefined( level.surv_items ) && a < level.surv_items.size; a++ )
			for ( i = 0; i < level.surv_items[ a ].size; i++ )
				if ( level.surv_items[ a ][ i ].rank == r && !issubstr( ", " + names + ", ", ", " + level.surv_items[ a ][ i ].name + ", " ) ) // an upgrade once, not per gun
				{
					if ( names != "" )
						names += ", ";
					names += level.surv_items[ a ][ i ].name;
				}
	}
	if ( names != "" )
		unlocks[ unlocks.size ] = "Unlocked: " + names;
	line = "";
	for ( i = 0; i < unlocks.size; i++ )
	{
		if ( line != "" )
			line += "   ";
		line += unlocks[ i ];
	}
	s = spawnstruct();
	s.title = "PROMOTED";
	s.line = maps\_cod4mod_survival_tables::rank_name( rank ) + "  (rank " + ( rank + 1 ) + ")";
	s.unlock = line;
	s.icon = maps\_cod4mod_survival_tables::rank_icon( rank );
	s.color = ( 1, 0.85, 0.3 );
	s.sound = "mp_level_up"; // CoD4 multiplayer's rank-up sound (tools/port_mp_map.py links it into each level)
	level.surv_splash_queue[ level.surv_splash_queue.size ] = s;
	level notify( "surv_splash" );
	log_line( "promoted to rank " + ( rank + 1 ) + " unlocks: " + line );
}

last_stand_over_on_end()
{
	self endon( "surv_last_stand_over" );
	level waittill( "surv_over" );
	self notify( "surv_last_stand_over" );
}

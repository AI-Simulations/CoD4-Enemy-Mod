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
	precacheshader( "white" );
	precacheshader( "black" );
	precacheshader( "damage_feedback" );
	precacheshader( "objective" );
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
}

start()
{
	cfg = level.surv;
	p = level.player;
	wait 0.05;
	waittillframeend;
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
	p.surv_xp = getdvarint( "cod4mod_surv_xp" );
	level.surv_rank_xp = maps\_cod4mod_survival_tables::rank_xp();
	p.surv_rank = rank_of( p.surv_xp );
	level.surv_wave = 0;
	level.surv_left = 0;
	level.surv_start_time = gettime();
	level.surv_intermission = true;

	remove_mission_helicopters();
	loadout();
	health_setup();
	p thread health_keep();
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
	if ( has_level_weapon( "fraggrenade" ) )
	{
		p giveweapon( "fraggrenade" );
		p setweaponammoclip( "fraggrenade", 2 );
	}
	if ( has_level_weapon( "flash_grenade" ) )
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
	p switchtoweapon( pistol );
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
// MW3 Survival doubles the player's health: 200 points. The engine keeps its own 0-100 health (its regeneration and
// overlay work on that scale; setting .health would also move .maxhealth) and stops at 1 (keep_alive), where it would
// report only part of a hit. So the script keeps the engine at 20 + points / 2.5 (never so low that a bullet is cut
// short) and ends the run when the points run out. Engine regeneration gives the points back.
health_setup()
{
	p = level.player;
	p setnormalhealth( 1 );
	p.surv_last_health = p.health;
}

health_keep()
{
	level endon( "surv_over" );
	for ( ;; )
	{
		self.surv_last_health = self.health;
		if ( self.surv_armor > 0 )
			self.dogs_dont_instant_kill = true;
		else
			self.dogs_dont_instant_kill = undefined;
		wait 0.05;
	}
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
			// in last stand a hit only drains the getup bar
			if ( gettime() - self.surv_downed_time > 2000 && gettime() - self.surv_getup_hit > 200 )
			{
				self.surv_getup -= 0.1;
				self.surv_getup_hit = gettime();
			}
			self setnormalhealth( 0.6 );
			self.surv_last_health = self.health;
			continue;
		}
		before = ( self.surv_last_health - 20 ) * 2.5;
		loss = amount;
		if ( self.surv_armor > 0 )
		{
			soak = int( min( amount, self.surv_armor ) );
			self.surv_armor -= soak;
			loss -= soak;
		}
		self.surv_wave_damage += amount;
		left = before - loss;
		// the engine cuts a hit at its own health: a hit that took all of it was bigger than what is left
		if ( self.health <= 1 && loss > 0 )
			left = 0;
		if ( isdefined( self.surv_god ) )
			left = before; // test aid: hits only wear the armor
		if ( !isdefined( type ) )
			type = "?";
		log_line( "hit " + amount + " " + type + " armor " + self.surv_armor + " health " + int( before ) + " -> " + int( left ) );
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
			self.health = 1;
			level thread game_over();
			return;
		}
		self setnormalhealth( ( 20 + min( left, 200 ) / 2.5 ) / 100 );
		self.surv_last_health = self.health;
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
	splash( "LAST STAND", "Kill an enemy to get back up!", ( 1, 0.3, 0.3 ) );
	elems = [];
	elems[ 0 ] = big_elem( 70, 1.3, "Kill an enemy to get back up!", ( 1, 1, 1 ) );
	elems[ 1 ] = bar_elem( 260, 330, 120, 6, ( 0, 0, 0 ), 0.6 );
	elems[ 1 ].horzalign = "center";
	elems[ 1 ].x = -60;
	elems[ 2 ] = bar_elem( 260, 330, 60, 6, ( 1, 0.2, 0.2 ), 0.9 );
	elems[ 2 ].horzalign = "center";
	elems[ 2 ].x = -60;
	for ( i = 1; i < 3; i++ )
	{
		elems[ i ].vertalign = "middle";
		elems[ i ].y = 86;
	}
	self.surv_getup = 0.5;
	self.surv_getup_hit = gettime();
	wait 2;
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
	for ( i = 0; i < elems.size; i++ )
		elems[ i ] destroy();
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
		p.surv_rank = rank;
		splash( "PROMOTED", maps\_cod4mod_survival_tables::rank_name( rank ) + "  (rank " + ( rank + 1 ) + ")", ( 1, 0.85, 0.3 ) );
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
	if ( level.surv_wave - 1 > getdvarint( "cod4mod_surv_best_" + level.script ) )
		logstring( "cmd:seta cod4mod_surv_best_" + level.script + " " + ( level.surv_wave - 1 ) );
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
		splash( "WAVE", wave_line( wave ), ( 1, 0.85, 0.3 ), wave );
		maps\_cod4mod_survival_ai::wave_spawn( wave );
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
		wave_reward( wave );
		level.surv_wave++;
		save_progress();
		maps\_cod4mod_survival_armory::unlock( wave );
		intermission();
	}
}

wave_line( wave )
{
	if ( wave == 1 )
		return "Hostiles inbound. Hold the area.";
	if ( wave % 5 == 0 )
		return "Heavy enemy armor inbound.";
	return "Enemy reinforcements inbound.";
}

// The first wave starts once the player moves, or after 15 s (MW3).
intro_wait()
{
	// MW3: the first wave waits until the player is ready: he moves, or holds Use away from a crate. No time-out.
	hint = big_elem( -132, 1.2, "Move or hold USE to start", ( 1, 1, 1 ) );
	wait 1;
	start = level.player.origin;
	held = 0;
	for ( ;; )
	{
		remove_mission_ai(); // nobody shoots before the first wave
		if ( distancesquared( start, level.player.origin ) > 64 * 64 || getdvar( "cod4mod_surv_cmd" ) == "go" )
			break;
		if ( level.player usebuttonpressed() && !isdefined( level.player.surv_near_armory ) && !isdefined( level.player.surv_menu ) )
			held += 0.1;
		else
			held = 0;
		if ( held >= 0.5 )
			break;
		wait 0.1;
	}
	if ( getdvar( "cod4mod_surv_cmd" ) == "go" )
		setdvar( "cod4mod_surv_cmd", "" );
	hint destroy();
}

// MW3 reward_calculation (solo): time, wave, kills, headshots, accuracy, damage taken
wave_reward( wave )
{
	p = level.player;
	time = int( ( gettime() - level.surv_wave_start ) / 1000 );
	shots = p.surv_shots - p.surv_wave_shots;
	hits = p.surv_hits - p.surv_wave_hits;
	acc = 0;
	if ( shots > 0 )
		acc = int( min( 100, 100 * hits / shots ) );
	total = int( 2 * max( 90 - time, 0 ) ) + wave * 25 + p.surv_wave_kills * 10 + p.surv_wave_headshots * 20 + int( max( acc - 25, 0 ) ) * 3 + int( max( 400 - p.surv_wave_damage * 2, 0 ) );
	log_line( "wave " + wave + " reward " + total + " time " + time + " kills " + p.surv_wave_kills + " acc " + acc + " damage " + p.surv_wave_damage );
	wait 1.5;
	panel = [];
	panel[ panel.size ] = big_elem( -40, 1.4, "Wave bonus", ( 0.55, 1, 0.55 ) );
	v = big_elem( -22, 1.6, "", ( 0.55, 1, 0.55 ) );
	v.label = &"SCRIPT_PLUS";
	v setvalue( total );
	panel[ panel.size ] = v;
	give_xp( total, "wave" );
	wait 4;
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
	level.hud[ "timer_label" ].alpha = 1;
	level.hud[ "timer" ].alpha = 1;
	level.hud[ "timer" ] settimer( total );
	level.hud[ "ready" ].alpha = 1;
	held = 0;
	while ( gettime() < end )
	{
		if ( level.player usebuttonpressed() && !isdefined( level.player.surv_near_armory ) && !isdefined( level.player.surv_menu ) )
			held += 0.05;
		else
			held = 0;
		if ( ( held >= 1 || getdvar( "cod4mod_surv_cmd" ) == "ready" ) && end - gettime() > 5500 )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			end = gettime() + 5000;
			level.hud[ "timer" ] settimer( 5 );
			level.hud[ "ready" ].alpha = 0;
			log_line( "ready up" );
		}
		wait 0.05;
	}
	level.hud[ "timer_label" ].alpha = 0;
	level.hud[ "timer" ].alpha = 0;
	level.hud[ "ready" ].alpha = 0;
}

// ---------------------------------------------------------------------------------
//	End of the run: summary, then play again (hold Use) or the main menu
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
	waves = level.surv_wave - 1;
	if ( waves < 0 )
		waves = 0;
	save_progress();
	log_line( "game over waves " + waves + " kills " + p.surv_kills + " headshots " + p.surv_headshots + " cash " + p.surv_cash_earned + " xp " + p.surv_xp_earned );
	time = int( ( gettime() - level.surv_start_time ) / 1000 );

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
	back fadeovertime( 1 );
	back.alpha = 0.75;
	elems[ elems.size ] = back;
	wait 1;
	elems[ elems.size ] = big_elem( -120, 2.2, "SURVIVAL OVER", ( 1, 0.5, 0.4 ) );
	elems[ elems.size ] = big_elem( -80, 1.6, "Survived to wave", ( 1, 1, 1 ) );
	v = big_elem( -80, 1.6, "", ( 1, 0.85, 0.3 ) );
	v.x = 110;
	v setvalue( waves );
	elems[ elems.size ] = v;
	rows = strtok( "Kills,Headshots,Money earned,XP earned,Time (seconds),Rank", "," );
	values = [];
	values[ 0 ] = p.surv_kills;
	values[ 1 ] = p.surv_headshots;
	values[ 2 ] = p.surv_cash_earned;
	values[ 3 ] = p.surv_xp_earned;
	values[ 4 ] = time;
	values[ 5 ] = p.surv_rank + 1;
	for ( i = 0; i < rows.size; i++ )
	{
		y = -40 + i * 20;
		l = big_elem( y, 1.3, rows[ i ], ( 0.8, 0.8, 0.8 ) );
		l.alignx = "right";
		l.x = -10;
		r = big_elem( y, 1.3, "", ( 1, 1, 1 ) );
		r.alignx = "left";
		r.x = 10;
		r setvalue( values[ i ] );
		elems[ elems.size ] = l;
		elems[ elems.size ] = r;
		wait 0.2;
	}
	elems[ elems.size ] = big_elem( 100, 1.3, "Hold USE to play again. Main menu in 20 seconds.", ( 0.55, 1, 0.55 ) );
	held = 0;
	for ( t = 0; t < 20; t += 0.05 )
	{
		if ( p usebuttonpressed() || getdvar( "cod4mod_surv_cmd" ) == "again" )
			held += 0.05;
		else
			held = 0;
		if ( held >= 0.6 )
		{
			setdvar( "cod4mod_surv_cmd", "" );
			log_line( "play again" );
			logstring( "cmd:devmap " + level.script );
			return;
		}
		wait 0.05;
	}
	log_line( "back to the menu" );
	logstring( "cmd:disconnect" );
}

// ---------------------------------------------------------------------------------
//	HUD
// ---------------------------------------------------------------------------------
text_elem( align, x, y, scale, text, color )
{
	e = newhudelem();
	e.alignx = tolower( align );
	e.aligny = "middle";
	e.horzalign = "left";
	e.vertalign = "top";
	e.x = x;
	e.y = y;
	e.font = "default";
	e.fontscale = scale;
	e.color = color;
	e.sort = 5;
	e.foreground = true;
	e.hidewheninmenu = true;
	if ( text != "" )
		e settext( text );
	return e;
}

big_elem( y, scale, text, color )
{
	e = newhudelem();
	e.alignx = "center";
	e.aligny = "middle";
	e.horzalign = "center";
	e.vertalign = "middle";
	e.x = 0;
	e.y = y;
	e.font = "objective";
	e.fontscale = scale;
	e.color = color;
	e.sort = 25;
	e.foreground = true;
	if ( text != "" )
		e settext( text );
	return e;
}

bar_elem( x, y, w, h, color, alpha )
{
	e = newhudelem();
	e.alignx = "left";
	e.aligny = "middle";
	e.horzalign = "left";
	e.vertalign = "top";
	e.x = x;
	e.y = y;
	e.color = color;
	e.alpha = alpha;
	e.sort = 4;
	e.foreground = true;
	e.hidewheninmenu = true;
	e setshader( "white", w, h );
	return e;
}

hud_init()
{
	level.hud = [];
	y = 112;
	level.hud[ "wave_label" ] = text_elem( "LEFT", 10, y, 1.5, "WAVE", ( 1, 0.85, 0.3 ) );
	level.hud[ "wave" ] = text_elem( "LEFT", 70, y, 1.5, "", ( 1, 0.85, 0.3 ) );
	level.hud[ "left_label" ] = text_elem( "LEFT", 10, y + 18, 1.2, "Enemies", ( 1, 0.6, 0.5 ) );
	level.hud[ "left" ] = text_elem( "LEFT", 70, y + 18, 1.2, "", ( 1, 0.6, 0.5 ) );
	level.hud[ "cash_label" ] = text_elem( "LEFT", 10, y + 36, 1.4, "$", ( 0.55, 1, 0.55 ) );
	level.hud[ "cash" ] = text_elem( "LEFT", 24, y + 36, 1.4, "", ( 0.55, 1, 0.55 ) );
	level.hud[ "popup" ] = text_elem( "LEFT", 90, y + 36, 1.2, "", ( 0.55, 1, 0.55 ) );
	level.hud[ "popup" ].label = &"SCRIPT_PLUS";
	level.hud[ "popup" ].alpha = 0;
	level.hud[ "armor_label" ] = text_elem( "LEFT", 10, y + 54, 1.2, "Armor", ( 0.6, 0.8, 1 ) );
	level.hud[ "armor" ] = text_elem( "LEFT", 70, y + 54, 1.2, "", ( 0.6, 0.8, 1 ) );
	level.hud[ "revives_label" ] = text_elem( "LEFT", 10, y + 70, 1.2, "Revives", ( 1, 0.6, 0.6 ) );
	level.hud[ "revives" ] = text_elem( "LEFT", 70, y + 70, 1.2, "", ( 1, 0.6, 0.6 ) );
	level.hud[ "kills_label" ] = text_elem( "LEFT", 10, y + 86, 1.2, "Kills", ( 1, 1, 1 ) );
	level.hud[ "kills" ] = text_elem( "LEFT", 70, y + 86, 1.2, "", ( 1, 1, 1 ) );
	// the rank line, then the XP bar under it with a clear gap (text is centred on its y, about 14 high at 1.2)
	level.hud[ "rank" ] = text_elem( "LEFT", 10, y + 104, 1.2, "", ( 1, 0.85, 0.3 ) );
	level.hud[ "xp_back" ] = bar_elem( 10, y + 120, 120, 4, ( 0, 0, 0 ), 0.6 );
	level.hud[ "xp_bar" ] = bar_elem( 10, y + 120, 1, 4, ( 1, 0.85, 0.3 ), 0.9 );
	level.hud[ "timer_label" ] = big_elem( -170, 1.3, "Next wave in", ( 1, 1, 1 ) );
	level.hud[ "timer_label" ].alpha = 0;
	level.hud[ "timer" ] = big_elem( -150, 1.6, "", ( 1, 0.85, 0.3 ) );
	level.hud[ "timer" ].alpha = 0;
	level.hud[ "ready" ] = big_elem( -132, 1.1, "Hold USE to start the next wave", ( 0.8, 0.8, 0.8 ) );
	level.hud[ "ready" ].alpha = 0;
	level.hud[ "hitmarker" ] = newhudelem();
	level.hud[ "hitmarker" ].alignx = "center";
	level.hud[ "hitmarker" ].aligny = "middle";
	level.hud[ "hitmarker" ].horzalign = "center";
	level.hud[ "hitmarker" ].vertalign = "middle";
	level.hud[ "hitmarker" ].alpha = 0;
	level.hud[ "hitmarker" ] setshader( "damage_feedback", 24, 24 );
	level.surv_splash_queue = [];
	level thread splash_think();
	level thread hud_think();
	hud_update();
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
			level.hud[ "armor" ] setvalue( a );
			alpha = 1;
			if ( a <= 0 )
				alpha = 0.35;
			level.hud[ "armor" ].alpha = alpha;
			level.hud[ "armor_label" ].alpha = alpha;
			last = a;
		}
		level.hud[ "left" ] setvalue( int( max( level.surv_left, 0 ) ) );
		wait 0.25;
	}
}

hud_update()
{
	p = level.player;
	level.hud[ "wave" ] setvalue( int( max( level.surv_wave, 1 ) ) );
	level.hud[ "cash" ] setvalue( p.surv_cash );
	level.hud[ "kills" ] setvalue( p.surv_kills );
	level.hud[ "revives" ] setvalue( p.surv_revives );
	alpha = 1;
	if ( p.surv_revives <= 0 )
		alpha = 0.35;
	level.hud[ "revives" ].alpha = alpha;
	level.hud[ "revives_label" ].alpha = alpha;
	rank = p.surv_rank;
	level.hud[ "rank" ] settext( "Rank " + ( rank + 1 ) + "  " + maps\_cod4mod_survival_tables::rank_name( rank ) );
	low = level.surv_rank_xp[ rank ];
	high = low + 1;
	if ( rank + 1 < level.surv_rank_xp.size )
		high = level.surv_rank_xp[ rank + 1 ];
	frac = 1;
	if ( high > low && rank + 1 < level.surv_rank_xp.size )
		frac = ( p.surv_xp - low ) / ( high - low );
	level.hud[ "xp_bar" ] setshader( "white", int( max( 1, 120 * min( frac, 1 ) ) ), 4 );
}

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
	hud_update();
	wait 1.2;
	e fadeovertime( 0.5 );
	e.alpha = 0;
	wait 0.5;
	level.surv_popup_total = 0;
}

hitmarker()
{
	e = level.hud[ "hitmarker" ];
	e.alpha = 1;
	e fadeovertime( 0.6 );
	e.alpha = 0;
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
		s = level.surv_splash_queue[ 0 ];
		rest = [];
		for ( i = 1; i < level.surv_splash_queue.size; i++ )
			rest[ rest.size ] = level.surv_splash_queue[ i ];
		level.surv_splash_queue = rest;
		t = big_elem( -110, 2, s.title, s.color );
		v = undefined;
		if ( isdefined( s.value ) )
		{
			t.alignx = "right";
			t.x = -2;
			v = big_elem( -110, 2, "", s.color );
			v.alignx = "left";
			v.x = 6;
			v setvalue( s.value );
			v setpulsefx( 40, 2600, 400 );
		}
		l = undefined;
		if ( s.line != "" )
			l = big_elem( -86, 1.2, s.line, ( 1, 1, 1 ) );
		t setpulsefx( 40, 2600, 400 );
		if ( isdefined( l ) )
			l setpulsefx( 40, 2600, 400 );
		wait 3.2;
		t destroy();
		if ( isdefined( v ) )
			v destroy();
		if ( isdefined( l ) )
			l destroy();
	}
}

// The intro screen (_introscreen.gsc main() calls this in Survival)
intro()
{
	wait 0.05;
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
	wait 2.5;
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
	wait 1.5;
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
		log_line( "t " + int( ( gettime() - level.surv_start_time ) / 1000 ) + " wave " + level.surv_wave + " left " + level.surv_left + " alive " + ai.size + " nearest " + int( near ) + " health " + int( ( p.health - 20 ) * 2.5 ) + " armor " + p.surv_armor + " cash " + p.surv_cash + " xp " + p.surv_xp + " kills " + p.surv_kills + " pos " + p.origin + " dirs" + dirs );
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
				level.player dodamage( 1000, level.player.origin );
				break;
			case "wave":
				level.surv_wave = int( a[ 1 ] ) - 1; // the next wave after the current one
				break;
			case "god":
				level.player.surv_god = true;
				break;
			case "near":
				maps\_cod4mod_survival_ai::pull_near();
				break;
		}
	}
}

#include common_scripts\utility;
#include maps\_utility;

// Survival enemies: the map's own axis spawners, moved to spawn points out of the player's sight, MW3 wave and AI tables.
// CoD4 stand-ins: juggernauts are "armored" soldiers (1000 health, LMG/shotgun spawner when the level has one),
// MW3's chemical/claymore soldiers and attack helicopters become RPG soldiers (rifle soldiers where the level has no RPG),
// martyrdom soldiers and dogs drop a live grenade when they die.

preload()
{
	level.surv_types = maps\_cod4mod_survival_tables::ai_types();
}

init()
{
	level.surv_enemies = [];
	level.surv_heli_list = [];
	level.surv_helis = 0;
	level.surv_heli_gun = level.surv.pistol;
	guns = strtok( "rpd m60e4 saw ak47 g3 m4_grunt g36c mp5", " " );
	for ( i = 0; i < guns.size; i++ )
		if ( maps\_cod4mod_survival::has_level_weapon( guns[ i ] ) )
		{
			level.surv_heli_gun = guns[ i ];
			break;
		}
	level.surv_repeated = 0;
	level.surv_pending = 0;
	level.surv_heli_list = [];
	level.surv_aggressive = false;
	find_spawners();
	rows = maps\_cod4mod_survival_tables::wave_rows( level.surv.tier );
	level.surv_waves = [];
	level.surv_repeat = [];
	for ( i = 0; i < rows.size; i++ )
	{
		w = wave_read( rows[ i ] );
		level.surv_waves[ w.num ] = w;
		if ( w.repeating )
			level.surv_repeat[ level.surv_repeat.size ] = w;
	}
	level.surv_last_table_wave = rows.size;
}

field( s )
{
	if ( s == "-" )
		return "";
	return s;
}

wave_read( row )
{
	c = strtok( row, "," );
	w = spawnstruct();
	w.num = int( c[ 0 ] );
	w.bossdelay = int( c[ 1 ] );
	w.squadtype = field( c[ 2 ] );
	w.count = 0;
	if ( c[ 3 ] != "-" )
		w.count = int( c[ 3 ] );
	w.specials = strtok( field( c[ 4 ] ), " " );
	w.special_counts = strtok( field( c[ 5 ] ), " " );
	w.bosses_ai = strtok( field( c[ 6 ] ), " " );
	w.bosses_nonai = strtok( field( c[ 7 ] ), " " );
	w.repeating = c[ 8 ] == "1";
	return w;
}

// Repeated composition wraps, difficulty advances every wave.
wave_get( num )
{
	level.surv_repeated = int( max( 0, num - level.surv_last_table_wave ) );
	if ( !level.surv_repeated )
		return level.surv_waves[ num ];
	return level.surv_repeat[ ( level.surv_repeated - 1 ) % level.surv_repeat.size ];
}

// ---------------------------------------------------------------------------------
//	Spawners: plain axis soldiers by weapon, dogs; the mission's named and scripted ones last
// ---------------------------------------------------------------------------------
find_spawners()
{
	level.surv_spawners = [];
	kinds = strtok( "rifle lmg shotgun rpg dog ally", " " );
	for ( i = 0; i < kinds.size; i++ )
		level.surv_spawners[ kinds[ i ] ] = [];
	all = getspawnerarray();
	for ( i = 0; i < all.size; i++ )
	{
		s = all[ i ];
		if ( !isdefined( s.classname ) || !issubstr( s.classname, "actor_" ) )
			continue;
		kind = spawner_kind( tolower( s.classname ) );
		if ( kind == "" )
			continue;
		if ( isdefined( s.script_noteworthy ) && s.script_noteworthy == "hiding_door_spawner" )
			continue;
		if ( isdefined( s.script_stealth ) || isdefined( s.script_patroller ) || isdefined( s.script_drone ) || isdefined( s.script_ignoreall ) || isdefined( s.script_vehiclewait ) || isdefined( s.script_startinghealth ) )
			continue;
		s.script_goalvolume = undefined; // the mission's volumes do not hold our spawn points
		level.surv_spawners[ kind ][ level.surv_spawners[ kind ].size ] = s;
	}
	// a few of each, the ones without scripted paths first
	for ( i = 0; i < kinds.size; i++ )
		level.surv_spawners[ kinds[ i ] ] = pick_spawners( level.surv_spawners[ kinds[ i ] ], 6 );
	level.surv_has_rpg = level.surv_spawners[ "rpg" ].size > 0;
	level.surv_has_dogs = level.surv_spawners[ "dog" ].size > 0;
	maps\_cod4mod_survival::log_line( "spawners rifle " + level.surv_spawners[ "rifle" ].size + " lmg " + level.surv_spawners[ "lmg" ].size + " shotgun " + level.surv_spawners[ "shotgun" ].size + " rpg " + level.surv_spawners[ "rpg" ].size + " dog " + level.surv_spawners[ "dog" ].size + " ally " + level.surv_spawners[ "ally" ].size );
}

spawner_kind( c )
{
	if ( issubstr( c, "dog" ) )
	{
		if ( issubstr( c, "enemy" ) )
			return "dog";
		return "";
	}
	if ( issubstr( c, "hero" ) || issubstr( c, "villain" ) || issubstr( c, "villian" ) || issubstr( c, "civilian" ) || issubstr( c, "vip" ) || issubstr( c, "pilot" ) || issubstr( c, "dead" ) )
		return "";
	if ( issubstr( c, "actor_ally" ) )
	{
		if ( issubstr( c, "_ar_" ) || issubstr( c, "_smg_" ) || issubstr( c, "_lmg_" ) )
			return "ally";
		return "";
	}
	if ( !issubstr( c, "actor_enemy" ) )
		return "";
	if ( issubstr( c, "_at_" ) )
		return "rpg";
	if ( issubstr( c, "_lmg_" ) )
		return "lmg";
	if ( issubstr( c, "_shtgn_" ) )
		return "shotgun";
	if ( issubstr( c, "_ar_" ) || issubstr( c, "_smg_" ) || issubstr( c, "_pstl_" ) )
		return "rifle";
	return "";
}

pick_spawners( list, most )
{
	plain = [];
	other = [];
	for ( i = 0; i < list.size; i++ )
	{
		if ( isdefined( list[ i ].target ) || isdefined( list[ i ].script_noteworthy ) || isdefined( list[ i ].targetname ) )
			other[ other.size ] = list[ i ];
		else
			plain[ plain.size ] = list[ i ];
	}
	out = [];
	// different classnames first (different guns and looks)
	seen = [];
	for ( pass = 0; pass < 2; pass++ )
	{
		pool = plain;
		if ( pass == 1 )
			pool = other;
		for ( i = 0; i < pool.size && out.size < most; i++ )
		{
			if ( isdefined( seen[ pool[ i ].classname ] ) )
				continue;
			seen[ pool[ i ].classname ] = true;
			out[ out.size ] = pool[ i ];
		}
	}
	for ( pass = 0; pass < 2; pass++ )
	{
		pool = plain;
		if ( pass == 1 )
			pool = other;
		for ( i = 0; i < pool.size && out.size < most; i++ )
		{
			dup = false;
			for ( j = 0; j < out.size; j++ )
				if ( out[ j ] == pool[ i ] )
					dup = true;
			if ( !dup )
				out[ out.size ] = pool[ i ];
		}
	}
	return out;
}

// ---------------------------------------------------------------------------------
//	Spawn points: from the map data, hidden from the player, 1200+ units away when possible
// ---------------------------------------------------------------------------------
hidden( org )
{
	p = level.player;
	if ( distancesquared( org, p.origin ) > 4500 * 4500 )
		return true;
	eye = p geteye();
	return !sighttracepassed( eye, org + ( 0, 0, 72 ), false, undefined ) && !sighttracepassed( eye, org + ( 0, 0, 48 ), false, undefined ) && !sighttracepassed( eye, org + ( 0, 0, 16 ), false, undefined );
}

// in front of the player and not far: the engine may count it as seen through foliage or thin cover
in_view( org )
{
	p = level.player;
	if ( distancesquared( org, p.origin ) > 2500 * 2500 )
		return false;
	return vectordot( vectornormalize( org - p geteye() ), anglestoforward( p getplayerangles() ) ) > 0;
}

spawn_point( nearest, farthest )
{
	if ( !isdefined( nearest ) )
		nearest = 1200;
	if ( !isdefined( farthest ) )
		farthest = 3200;
	p = level.player.origin;
	spots = level.surv.spawns;
	good = [];
	far = [];
	fard = [];
	for ( i = 0; i < spots.size; i++ )
	{
		d = distance( spots[ i ], p );
		if ( d < 500 || !hidden( spots[ i ] ) )
			continue;
		if ( d >= nearest && d <= farthest )
			good[ good.size ] = spots[ i ];
		far[ far.size ] = spots[ i ];
		fard[ fard.size ] = d;
	}
	if ( good.size )
		return good[ randomint( good.size ) ];
	if ( far.size )
	{
		// the closest of the hidden ones beyond the range, else the farthest hidden one
		best = 0;
		for ( i = 1; i < far.size; i++ )
		{
			if ( fard[ best ] < nearest && fard[ i ] > fard[ best ] )
				best = i;
			else if ( fard[ best ] >= nearest && fard[ i ] >= nearest && fard[ i ] < fard[ best ] )
				best = i;
		}
		return far[ best ];
	}
	// everything in sight: the farthest point
	best = spots[ 0 ];
	for ( i = 1; i < spots.size; i++ )
		if ( distancesquared( spots[ i ], p ) > distancesquared( best, p ) )
			best = spots[ i ];
	return best;
}

spawn_guy( kind, spot )
{
	list = level.surv_spawners[ kind ];
	if ( !list.size )
		list = level.surv_spawners[ "rifle" ];
	if ( !list.size )
		return undefined;
	for ( tries = 0; tries < 6; tries++ )
	{
		while ( getaiarray().size >= 28 )
			wait 0.5;
		s = list[ randomint( list.size ) ];
		s.origin = spot + ( randomintrange( -32, 32 ), randomintrange( -32, 32 ), 8 );
		s.count = 1;
		guy = s stalingradspawn();
		if ( !spawn_failed( guy ) )
		{
			if ( distancesquared( guy.origin, spot ) > 300 * 300 )
			{
				maps\_cod4mod_survival::log_line( "spawned " + int( distance( guy.origin, spot ) ) + " from the spot by " + s.classname + " at " + guy.origin + " spawner " + s.origin );
				if ( hidden( guy.origin ) )
					guy teleport( spot + ( 0, 0, 8 ) );
			}
			return guy;
		}
		wait 0.1;
	}
	return undefined;
}

// ---------------------------------------------------------------------------------
//	Waves (MW3 spawn_wave: squads of 3, one reinforcement squad, specials, bosses)
// ---------------------------------------------------------------------------------
squad_sizes( count )
{
	squads = [];
	if ( count <= 0 )
		return squads;
	if ( count <= 3 )
	{
		squads[ 0 ] = count;
		return squads;
	}
	rest = count % 3;
	for ( i = 0; i < int( count / 3 ); i++ )
		squads[ i ] = 3;
	if ( rest == 1 )
	{
		squads[ squads.size - 1 ] -= 1;
		squads[ squads.size ] = 2;
	}
	else if ( rest == 2 )
		squads[ squads.size ] = 2;
	return squads;
}

wave_spawn( num, w )
{
	level.surv_aggressive = false;
	squads = squad_sizes( w.count );
	total = 0;
	for ( i = 0; i < squads.size; i++ )
		total += squads[ i ];
	if ( squads.size )
		total += squads[ 0 ];
	specials = [];
	counts = [];
	for ( i = 0; i < w.specials.size && i < w.special_counts.size; i++ )
	{
		specials[ specials.size ] = w.specials[ i ];
		counts[ counts.size ] = int( w.special_counts[ i ] );
		total += int( w.special_counts[ i ] );
	}
	bosses = [];
	for ( i = 0; i < w.bosses_ai.size; i++ )
		bosses[ bosses.size ] = w.bosses_ai[ i ];
	// attack helicopters: the level's own enemy helicopter, or two RPG soldiers each where it has none
	helis = 0;
	for ( i = 0; i < w.bosses_nonai.size; i++ )
	{
		if ( isdefined( level.surv.heli_model ) )
		{
			helis++;
			continue;
		}
		bosses[ bosses.size ] = "chopper";
		bosses[ bosses.size ] = "chopper";
	}
	total += bosses.size + helis;
	level.surv_left = total;
	maps\_cod4mod_survival::log_line( "wave " + num + " table " + w.num + " repeated " + level.surv_repeated + " type " + w.squadtype + " squads " + squads.size + " specials " + specials.size + " bosses " + bosses.size + " total " + total );

	// the squads, MW3's one reinforcement squad and the specials (two at a time) come in as groups, one after another
	queue = [];
	for ( i = 0; i < squads.size; i++ )
	{
		queue[ queue.size ] = spawn_group( "squad", w.squadtype, squads[ i ] );
		if ( i >= 1 && i - 1 < specials.size ) // a special group after each squad from the second on
			queue = add_specials( queue, specials[ i - 1 ], counts[ i - 1 ] );
	}
	for ( i = int( max( squads.size - 1, 0 ) ); i < specials.size; i++ )
		queue = add_specials( queue, specials[ i ], counts[ i ] );
	reserve = undefined;
	if ( squads.size )
		reserve = spawn_group( "squad", w.squadtype, squads[ 0 ] );
	level.surv_boss_pending = bosses.size + helis;
	level.surv_leader_lost = false;
	level thread wave_pacer( num, queue, reserve );
	level thread alive_log( num );
	if ( bosses.size )
		level thread spawn_bosses( bosses, w.bossdelay );
	if ( helis )
		level thread spawn_helis( helis, w.bossdelay );
}

// enemies left reach 0: kills, or spawns that failed, or nobody alive for 10 s
wave_wait()
{
	level endon( "surv_over" );
	empty = 0;
	while ( level.surv_left > 0 )
	{
		up = alive_enemies().size;
		if ( !level.surv_aggressive && !level.surv_queued && up + level.surv_pending <= 4 )
		{
			level.surv_aggressive = true;
			level notify( "surv_aggressive" );
		}
		if ( up || level.surv_helis || level.surv_queued || level.surv_pending || level.surv_boss_pending )
			empty = 0;
		else if ( !empty )
			empty = gettime();
		else if ( gettime() - empty >= 10000 )
		{
			level.surv_left = 0;
			break;
		}
		level waittill_notify_or_timeout( "axis_died", 0.5 );
	}
	level.surv_aggressive = false;
}

alive_enemies()
{
	alive = [];
	for ( i = 0; i < level.surv_enemies.size; i++ )
		if ( isalive( level.surv_enemies[ i ] ) )
			alive[ alive.size ] = level.surv_enemies[ i ];
	level.surv_enemies = alive;
	return alive;
}

enemy_lost()
{
	level.surv_left--;
	level notify( "axis_died" );
}

spawn_squad( type, size )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	spot = spawn_point( 1800, 3600 );
	leader = false;
	for ( i = 0; i < size; i++ )
	{
		guy = spawn_guy( kind_of( type ), spot );
		level.surv_pending = int( max( 0, level.surv_pending - 1 ) );
		if ( !isdefined( guy ) )
		{
			enemy_lost();
			continue;
		}
		guy thread setup_enemy( type );
		if ( !leader )
		{
			guy.surv_leader = true;
			leader = true;
		}
		wait 0.2;
	}
}

spawn_group( kind, type, size )
{
	g = spawnstruct();
	g.kind = kind;
	g.type = type;
	g.count = size; // .size is the engine's array size
	return g;
}

add_specials( queue, type, count )
{
	for ( n = count; n > 0; n -= 2 )
		queue[ queue.size ] = spawn_group( "special", type, int( min( 2, n ) ) );
	return queue;
}

// How many wave enemies may be up at once: 8 at first, more with the wave and the tier, never over 14.
alive_cap( num )
{
	return int( min( 14, 8 + int( num / 3 ) + level.surv.tier - 1 ) );
}

// Fill available slots from far points. The first lost leader releases one reserve.
wave_pacer( num, queue, reserve )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	cap = alive_cap( num );
	level.surv_pending = 0;
	level.surv_queued = queue.size;
	if ( isdefined( reserve ) )
		level.surv_queued++;
	groups = level.surv_queued;
	i = 0;
	while ( level.surv_queued > 0 )
	{
		up = alive_enemies().size + level.surv_pending;
		send_reserve = isdefined( reserve ) && ( level.surv_leader_lost || ( i == queue.size && !up ) );
		if ( send_reserve )
			g = reserve;
		else if ( i < queue.size )
			g = queue[ i ];
		else
		{
			wait 0.25;
			continue;
		}
		if ( up + g.count > cap )
		{
			wait 0.25;
			continue;
		}
		if ( send_reserve )
			reserve = undefined;
		else
			i++;
		level.surv_queued--;
		level.surv_pending += g.count;
		maps\_cod4mod_survival::log_line( "wave " + num + " group " + ( groups - level.surv_queued ) + "/" + groups + " " + g.type + " x" + g.count + " alive " + alive_enemies().size + " cap " + cap );
		if ( g.kind == "squad" )
			level thread spawn_squad( g.type, g.count );
		else
			level thread spawn_special( g.type, g.count );
		wait 0.5;
	}
}

// the proof of the pacing: alive enemies every 3 s of a wave
alive_log( num )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	for ( ;; )
	{
		wait 3;
		maps\_cod4mod_survival::log_line( "wave " + num + " alive " + alive_enemies().size + " left " + level.surv_left + " cap " + alive_cap( num ) );
	}
}

spawn_special( type, count )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	if ( issubstr( type, "dog" ) && !level.surv_has_dogs )
		type = "martyrdom"; // no dogs in this level: martyrdom soldiers instead
	maps\_cod4mod_survival::log_line( "special " + type + " x" + count + " from " + kind_of( type ) + " spawners" );
	for ( i = 0; i < count; i++ )
	{
		wait 0.6;
		guy = spawn_guy( kind_of( type ), spawn_point() );
		level.surv_pending = int( max( 0, level.surv_pending - 1 ) );
		if ( !isdefined( guy ) )
		{
			enemy_lost();
			continue;
		}
		guy thread setup_enemy( type );
	}
}

spawn_bosses( bosses, delay )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	if ( delay && !level.surv_aggressive )
		level waittill( "surv_aggressive" );
	jugs = 0;
	rpgs = 0;
	for ( i = 0; i < bosses.size; i++ )
	{
		if ( bosses[ i ] == "chopper" )
			rpgs++;
		else
			jugs++;
	}
	if ( jugs == 1 )
		maps\_cod4mod_survival::splash( "ARMORED ENEMY", "Heavy armor spotted. Use explosives.", ( 1, 0.4, 0.3 ) );
	else if ( jugs > 1 )
		maps\_cod4mod_survival::splash( "ARMORED ENEMIES", jugs + " heavily armored soldiers inbound.", ( 1, 0.4, 0.3 ) );
	if ( rpgs )
		maps\_cod4mod_survival::splash( "RPG TEAM", "Anti-armor team moving in.", ( 1, 0.4, 0.3 ) );
	for ( i = 0; i < bosses.size; i++ )
	{
		guy = spawn_guy( kind_of( bosses[ i ] ), spawn_point() );
		level.surv_boss_pending--;
		if ( !isdefined( guy ) )
		{
			enemy_lost();
			continue;
		}
		guy thread setup_enemy( bosses[ i ] );
		wait 1;
	}
}

// ---------------------------------------------------------------------------------
//	MW3 attack helicopter: the level's own enemy helicopter (mi28, hind or mi17) circles the player and fires bursts at
//	him when it sees him. Bullets and explosives bring it down; the kill pays the chopper XP.
// ---------------------------------------------------------------------------------
spawn_helis( count, delay )
{
	level endon( "surv_over" );
	level endon( "wave_ended" );
	if ( delay && !level.surv_aggressive )
		level waittill( "surv_aggressive" );
	maps\_cod4mod_survival::splash( "ATTACK HELICOPTER", "Enemy helicopter inbound. Use rockets.", ( 1, 0.4, 0.3 ) );
	for ( i = 0; i < count; i++ )
	{
		level thread heli_attack();
		wait 5;
	}
}

heli_attack()
{
	cfg = level.surv;
	p = level.player;
	from = spawn_point( 2500, 5000 ) + ( 0, 0, 1400 );
	angles = vectortoangles( ( p.origin[ 0 ] - from[ 0 ], p.origin[ 1 ] - from[ 1 ], 0 ) );
	heli = spawnvehicle( cfg.heli_model, "surv_heli", cfg.heli_type, from, ( 0, angles[ 1 ], 0 ) );
	level.surv_boss_pending--;
	if ( !isdefined( heli ) )
	{
		enemy_lost();
		return;
	}
	heli.vehicletype = cfg.heli_type; // spawnvehicle() leaves the script field unset (maps\_vehicle::vehicle_spawn sets it too)
	heli.script_team = "axis";
	heli.delete_on_death = true;
	heli.script_crashtypeoverride = "none"; // no crash path: the levels have no helicopter crash locations
	maps\_vehicle::vehicle_init( heli );
	level.surv_heli_list[ level.surv_heli_list.size ] = heli; // on the minimap, as MW3's
	heli.delete_on_death = true;
	heli.maxhealth = 100000; // the script keeps the helicopter's health (heli_damage)
	heli.health = 100000;
	level.surv_helis++;
	maps\_cod4mod_survival::log_line( "heli " + cfg.heli_type + " spawned at " + from );
	heli thread heli_death_log();
	heli thread heli_fly();
	heli thread heli_gun();
	heli heli_damage();
}

heli_death_log()
{
	self waittill( "death", attacker );
	a = "none";
	if ( isdefined( attacker ) && isdefined( attacker.classname ) )
		a = attacker.classname;
	maps\_cod4mod_survival::log_line( "heli entity died at " + self.origin + " attacker " + a );
}

heli_fly()
{
	self endon( "death" );
	self endon( "surv_heli_down" );
	self setspeed( 50, 20, 20 );
	self sethoverparams( 60, 20, 10 );
	self setlookatent( level.player );
	for ( ;; )
	{
		p = level.player.origin;
		a = randomint( 360 );
		r = randomintrange( 700, 1300 );
		self setvehgoalpos( p + ( cos( a ) * r, sin( a ) * r, randomintrange( 650, 900 ) ), 1 );
		self waittill_notify_or_timeout( "goal", 10 );
		wait randomfloatrange( 2, 4 );
	}
}

heli_gun()
{
	self endon( "death" );
	self endon( "surv_heli_down" );
	level endon( "surv_over" );
	wait 4;
	for ( ;; )
	{
		p = level.player;
		muzzle = self.origin + ( 0, 0, -160 ) + vector_multiply( anglestoforward( self.angles ), 260 ); // clear of its own hull
		if ( !( isdefined( p.ignoreme ) && p.ignoreme ) && distancesquared( muzzle, p.origin ) < 3500 * 3500 && sighttracepassed( muzzle, p geteye(), false, self ) )
		{
			for ( i = 0; i < 10; i++ )
			{
				target = p geteye() + ( randomintrange( -80, 80 ), randomintrange( -80, 80 ), randomintrange( -60, 20 ) );
				magicbullet( level.surv_heli_gun, muzzle, target );
				wait 0.1;
			}
		}
		wait randomfloatrange( 1.5, 3 );
	}
}

heli_damage()
{
	info = level.surv_types[ "chopper" ];
	hp = int( 5250 * ( 1 + level.surv_repeated * 0.1 ) );
	killer = undefined;
	for ( ;; )
	{
		self waittill( "damage", amount, attacker, dir, point, type );
		self.health = 100000;
		if ( !isdefined( self.surv_force_down ) && ( !isdefined( attacker ) || ( isdefined( attacker.team ) && attacker.team == "axis" ) ) )
			continue; // its own bullets and the enemy's
		if ( isdefined( type ) && ( issubstr( type, "PROJECTILE" ) || issubstr( type, "EXPLOSIVE" ) || issubstr( type, "GRENADE" ) ) )
			amount *= 2;
		hp -= amount;
		if ( isdefined( attacker ) && attacker == level.player )
			maps\_cod4mod_survival::hitmarker();
		if ( hp <= 0 )
		{
			killer = attacker;
			break;
		}
	}
	self.surv_dead = true;
	self notify( "surv_heli_down" );
	level.surv_helis--;
	enemy_lost();
	maps\_cod4mod_survival::log_line( "heli down" );
	if ( isdefined( killer ) && killer == level.player && !level.surv_over )
	{
		p = level.player;
		p.surv_kill_time = gettime();
		p notify( "surv_kill" );
		p.surv_kills++;
		p.surv_wave_kills++;
		xp = 1000;
		if ( isdefined( info ) && isdefined( info.xp ) )
			xp = info.xp;
		maps\_cod4mod_survival::give_xp( xp, "kill" );
	}
	self thread heli_crash();
}

heli_crash()
{
	if ( !isdefined( self ) )
		return;
	playfx( level.surv_fx, self.origin );
	thread maps\_cod4mod_survival_armory::boom_sound( self.origin );
	self clearlookatent();
	self setspeed( 90, 45, 45 );
	self setyawspeed( 180, 90, 90 );
	trace = bullettrace( self.origin, self.origin - ( 0, 0, 2000 ), false, self );
	crash_pos = self.origin - ( 0, 0, 600 );
	if ( trace[ "fraction" ] < 1 )
		crash_pos = trace[ "position" ] + ( 0, 0, 40 );
	self setvehgoalpos( crash_pos, 0 );
	for ( t = 0; t < 2.4; t += 0.4 )
	{
		if ( !isdefined( self ) )
			return;
		playfx( level.surv_fx_small, self.origin );
		if ( distance( self.origin, crash_pos ) < 120 )
			break;
		wait 0.4;
	}
	if ( !isdefined( self ) )
		return;
	playfx( level.surv_fx, self.origin );
	thread maps\_cod4mod_survival_armory::boom_sound( self.origin );
	earthquake( 0.5, 0.8, self.origin, 1600 );
	self delete();
}

kind_of( type )
{
	if ( issubstr( type, "dog" ) )
		return "dog";
	if ( issubstr( type, "jug" ) )
	{
		if ( level.surv_spawners[ "lmg" ].size && ( type != "jug_riotshield" || !level.surv_spawners[ "shotgun" ].size ) )
			return "lmg";
		if ( level.surv_spawners[ "shotgun" ].size )
			return "shotgun";
		return "rifle";
	}
	if ( type == "chemical" || type == "claymore" || type == "chopper" )
	{
		if ( level.surv_has_rpg )
			return "rpg";
		return "rifle";
	}
	if ( type == "martyrdom" && level.surv_spawners[ "shotgun" ].size && randomint( 2 ) )
		return "shotgun";
	return "rifle";
}

// Accuracy by range, every 0.5 s. All: full up to 1000 units, down to 10 % at 2000 (snipers keep theirs). MW3's easy and
// martyrdom soldiers carry shotguns (1887, USAS12): what they fire lands up close only. CoD4's stand-ins hold rifles, so their
// accuracy follows a shotgun's reach: the table's within 350 units, down to 15 % of it at 900.
range_accuracy( base, shotgun )
{
	self endon( "death" );
	far = !sniper( self.weapon );
	for ( ;; )
	{
		d = distance( self.origin, level.player.origin );
		f = 1;
		if ( shotgun )
			f = max( 0.15, min( 1, 1 - ( d - 350 ) / 550 * 0.85 ) );
		else if ( far )
			f = max( 0.1, min( 1, 1 - ( d - 1000 ) / 1000 * 0.9 ) );
		self.baseaccuracy = base * f;
		wait 0.5;
	}
}

sniper( weapon )
{
	w = tolower( weapon );
	return issubstr( w, "dragunov" ) || issubstr( w, "m40" ) || issubstr( w, "remington700" ) || issubstr( w, "barrett" ) || issubstr( w, "m21" ) || issubstr( w, "scoped" );
}

// ---------------------------------------------------------------------------------
//	Enemy setup (MW3 setup_attributes) and behaviour: hunt the player, stragglers pushed closer
// ---------------------------------------------------------------------------------
setup_enemy( type )
{
	self endon( "death" );
	info = level.surv_types[ type ];
	if ( !isdefined( info ) )
		info = level.surv_types[ "regular" ];
	self.surv_type = type;
	self.surv_xp = info.xp;
	level.surv_enemies[ level.surv_enemies.size ] = self;
	self thread enemy_death();
	self thread enemy_hits();
	if ( getdvarint( "cod4mod_surv_shotlog" ) ) // test: the distance of every shot an enemy fires
	{
		self thread engage_log();
	}
	self notify( "stop_going_to_node" );
	self.ignoreall = false;
	self.ignoreme = false;
	self.pacifist = false;
	self.fixednode = false;
	// MW3's AI closes in and fights at mid range: no sight past 2000 units (scoped rifles 3500), so far ones advance instead of
	// plinking from across the map (it was 8192: engagements reached 2300 on overgrown)
	self.maxsightdistsqrd = 2000 * 2000;
	if ( sniper( self.weapon ) )
		self.maxsightdistsqrd = 3500 * 3500;
	health = ai_health( info );
	self.health = health;
	self.maxhealth = health;
	if ( self.type != "dog" )
	{
		self.a.disableLongDeath = true;
		self.baseaccuracy = info.accuracy * ( 1 + level.surv_repeated * 0.2 );
		shotgun = ( type == "easy" || type == "martyrdom" ) && !issubstr( tolower( self.weapon ), "winchester" ) && !issubstr( tolower( self.weapon ), "m1014" );
		self thread range_accuracy( self.baseaccuracy, shotgun );
		self.moveplaybackrate = min( info.speed * ( 1 + level.surv_repeated * 0.05 ), 1.25 );
		self.grenadeammo = 1;
		if ( type == "easy" )
			self.grenadeammo = 0;
		self.ignoresuppression = true;
		self.suppressionwait = 0;
		if ( isdefined( self.secondaryweapon ) && ( self.secondaryweapon == "gp25" || self.secondaryweapon == "m203" || self.secondaryweapon == "m203_m4" ) )
			self.secondaryweapon = "none";
		self thread sight_fire_guard();
	}
	if ( issubstr( type, "jug" ) )
	{
		self.a.disablePain = true;
		self.allowpain = false;
		self.grenadeawareness = 0;
		self.moveplaybackrate = 0.85;
		self.walkdist = 1000;
	}
	self thread hunt();
	if ( type == "martyrdom" || type == "dog_splode" )
		self thread martyrdom();
}

sight_fire_guard()
{
	self endon( "death" );
	for ( ;; )
	{
		if ( level.surv_over )
			return;
		if ( isdefined( level.player ) && self cansee( level.player ) )
			self.dontevershoot = false;
		else
			self.dontevershoot = true;
		wait 0.15;
	}
}

ai_health( info )
{
	return int( info.health * ( 1 + level.surv_repeated * 0.1 ) * 4 );
}

mw3_class_scale( attacker, type )
{
	if ( !isdefined( type ) || !issubstr( type, "BULLET" ) || !isdefined( attacker ) )
		return 1;
	w = undefined;
	if ( isplayer( attacker ) )
		w = attacker getcurrentweapon();
	else if ( isai( attacker ) )
		w = attacker.weapon;
	if ( !isdefined( w ) || w == "none" )
		return 1;
	if ( sniper( w ) )
		return 1;
	switch ( weaponclass( w ) )
	{
		case "rifle": return 0.42;
		case "smg": return 0.40;
		case "mg": return 0.35;
		case "pistol": return 0.28;
		case "spread": return 0.45;
	}
	return 1;
}

enemy_hits()
{
	self endon( "death" );
	for ( ;; )
	{
		self waittill( "damage", amount, attacker, direction_vec, point, type );
		if ( isdefined( self.surv_boost_time ) && self.surv_boost_time == gettime() && amount == self.surv_boost )
			continue;
		if ( isdefined( attacker ) && attacker == level.player )
		{
			level.player.surv_hits++;
			maps\_cod4mod_survival::hitmarker();
		}
		scale = mw3_class_scale( attacker, type );
		if ( isdefined( attacker ) && attacker == level.player && isdefined( attacker.surv_perks ) )
		{
			if ( isdefined( attacker.surv_perks[ "perk_bulletdamage" ] ) )
				scale = scale * 1.4;
			if ( isdefined( attacker.surv_perks[ "perk_rof" ] ) )
				scale = scale * 1.25;
		}
		extra = int( amount * ( scale * 4 - 1 ) + 0.5 );
		if ( extra >= 1 )
		{
			self.surv_boost = extra;
			self.surv_boost_time = gettime();
			self.surv_boost_loc = self.damagelocation;
			self.surv_boost_type = type;
			if ( isdefined( attacker ) )
				self dodamage( extra, self.origin, attacker );
			else
				self dodamage( extra, self.origin );
		}
	}
}

enemy_death()
{
	self waittill( "death", attacker, type );
	pos = undefined;
	if ( isdefined( self ) )
		pos = self.origin;
	if ( isdefined( pos ) )
		level thread clean_bad_drops( pos );
	if ( isdefined( self ) && isdefined( self.surv_leader ) )
		level.surv_leader_lost = true;
	enemy_lost();
	if ( !isdefined( self ) )
		return;
	if ( !isdefined( attacker ) || attacker != level.player )
		return;
	p = level.player;
	p.surv_kill_time = gettime();
	p notify( "surv_kill" ); // gets the player up from last stand
	maps\_cod4mod_survival::hitmarker();
	p.surv_kills++;
	p.surv_wave_kills++;
	xp = self.surv_xp;
	loc = self.damagelocation;
	if ( isdefined( self.surv_boost_time ) && self.surv_boost_time == gettime() )
	{
		loc = self.surv_boost_loc;
		type = self.surv_boost_type;
	}
	if ( isdefined( loc ) && ( loc == "head" || loc == "helmet" ) && ( !isdefined( type ) || type != "MOD_MELEE" ) )
	{
		p.surv_headshots++;
		p.surv_wave_headshots++;
		xp += 50;
	}
	maps\_cod4mod_survival::give_xp( xp, "kill" );
}

clean_bad_drops( pos )
{
	waittillframeend;
	wait 0.1;
	bad = strtok( "weapon_gp25 weapon_m203 weapon_m203_m4 weapon_defaultweapon", " " );
	for ( i = 0; i < bad.size; i++ )
	{
		ents = getentarray( bad[ i ], "classname" );
		for ( j = 0; j < ents.size; j++ )
			if ( isdefined( ents[ j ] ) && distance( ents[ j ].origin, pos ) < 128 )
				ents[ j ] delete();
	}
}

// MW3 martyrdom: a live grenade drops where the soldier dies
martyrdom()
{
	self waittill( "death" );
	if ( !isdefined( self ) )
		return;
	org = self.origin + ( 0, 0, 8 );
	nade = spawn( "script_model", org );
	nade setmodel( level.surv.grenade_model );
	nade.angles = ( 0, randomint( 360 ), 90 );
	wait 2.5;
	maps\_cod4mod_survival::log_line( "martyrdom blast at " + org );
	playfx( level.surv_fx_small, org );
	nade playsound( level.surv.small_sound );
	radiusdamage( org + ( 0, 0, 12 ), 256, 160, 20 );
	earthquake( 0.4, 0.6, org, 800 );
	nade delete();
}

hunt()
{
	self endon( "death" );
	wait 0.05;
	self notify( "stop_going_to_node" );
	start = gettime();
	best = distance( self.origin, level.player.origin );
	best_time = gettime();
	for ( ;; )
	{
		if ( level.surv_over )
			return;
		d = distance( self.origin, level.player.origin );
		radius = 900 - ( gettime() - start ) / 1000 * 40; // MW3: they push in (was 1400, down to 320)
		if ( level.surv_aggressive )
			radius = 160;
		if ( self.type == "dog" )
			radius = 64;
		radius = max( radius, 256 );
		if ( level.surv_aggressive || self.type == "dog" )
			radius = min( radius, 160 );
		self.goalradius = int( radius );
		self setgoalentity( level.player );
		if ( d < best - 150 )
		{
			best = d;
			best_time = gettime();
		}
		// a straggler that has not come closer for 20 s (12 s when few are left) moves to a hidden spot nearer
		limit = 20000;
		if ( level.surv_aggressive )
			limit = 12000;
		if ( gettime() - best_time > limit && d > 900 )
		{
			self push_closer();
			best = distance( self.origin, level.player.origin );
			best_time = gettime();
		}
		wait 1;
	}
}

push_closer()
{
	if ( !hidden( self.origin ) )
		return;
	spot = spawn_point( 1000, 1600 );
	if ( distancesquared( spot, level.player.origin ) >= distancesquared( self.origin, level.player.origin ) )
		return;
	if ( !hidden( spot ) || in_view( spot ) || in_view( self.origin ) )
		return; // the engine refuses a teleport the player could see, also behind thin cover
	from = self.origin;
	maps\_cod4mod_survival::log_line( "straggler teleport to " + spot );
	self teleport( spot + ( 0, 0, 8 ) );
	wait 0.05;
	if ( isalive( self ) && distancesquared( self.origin, from ) > 100 * 100 )
		maps\_cod4mod_survival::log_line( "straggler moved to " + spot );
}

// ---------------------------------------------------------------------------------
//	End of the run, test aids
// ---------------------------------------------------------------------------------
stop_all()
{
	ai = getaiarray();
	for ( i = 0; i < ai.size; i++ )
	{
		ai[ i ].ignoreall = true;
		ai[ i ] setgoalpos( ai[ i ].origin );
	}
	if ( isdefined( level.surv_heli_list ) )
		for ( i = 0; i < level.surv_heli_list.size; i++ )
		{
			h = level.surv_heli_list[ i ];
			if ( isdefined( h ) )
			{
				h.surv_dead = true;
				h notify( "surv_heli_down" );
				h delete();
			}
		}
}

kill_all()
{
	for ( i = 0; i < level.surv_heli_list.size; i++ )
		if ( isdefined( level.surv_heli_list[ i ] ) )
		{
			level.surv_heli_list[ i ].surv_force_down = true;
			level.surv_heli_list[ i ] notify( "damage", 99999 );
		}
	ai = alive_enemies();
	for ( i = 0; i < ai.size; i++ )
		ai[ i ] dodamage( ai[ i ].health + 1000, ai[ i ].origin );
}

// test aids: face the first live helicopter; bring it down as if the player did
look_heli()
{
	for ( i = 0; i < level.surv_heli_list.size; i++ )
		if ( isdefined( level.surv_heli_list[ i ] ) && !isdefined( level.surv_heli_list[ i ].surv_force_down ) )
		{
			level.player setplayerangles( vectortoangles( level.surv_heli_list[ i ].origin - level.player geteye() ) );
			return;
		}
}

shoot_heli()
{
	for ( i = 0; i < level.surv_heli_list.size; i++ )
		if ( isdefined( level.surv_heli_list[ i ] ) )
		{
			level.surv_heli_list[ i ] notify( "damage", 99999, level.player, ( 0, 0, 1 ), level.surv_heli_list[ i ].origin, "MOD_PROJECTILE" );
			return;
		}
}

pull_near()
{
	ai = alive_enemies();
	for ( i = 0; i < ai.size; i++ )
	{
		spot = spawn_point( 500, 900 );
		if ( hidden( ai[ i ].origin ) && !in_view( spot ) )
			ai[ i ] teleport( spot + ( 0, 0, 8 ) );
	}
}

engage_log()
{
	self endon( "death" );
	for ( ;; )
	{
		wait 0.5;
		if ( isdefined( self.enemy ) && self.enemy == level.player && self cansee( level.player ) )
			maps\_cod4mod_survival::log_line( "engaged " + int( distance( self.origin, level.player.origin ) ) + " acc " + self.baseaccuracy );
	}
}

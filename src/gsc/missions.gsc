
// ---------------------------------------------------------------- every mission: the AI hero plays it like a player would

spotted()
{
	if ( !isdefined( level.flag ) || !isdefined( level.flag[ "_stealth_spotted" ] ) )
		return true;
	return level.flag[ "_stealth_spotted" ];
}

found_corpse()
{
	return isdefined( level.flag[ "_stealth_found_corpse" ] ) && level.flag[ "_stealth_found_corpse" ];
}

begin()
{
	level.enemy_mode = true;
	level.hero = level.player;
	level.hero_spot = level.player.origin;
	level.hero_angles = level.player.angles;
	level.seen_time = -100000;
	level.seen_way = ( 0, 0, 0 );
	level.obj_pos = undefined;
	level.last_kill_by_player = false;
	level.player logstring( "axis" );
	level.player logstring( "keep_alive" );
	level.friendlyFireDisabled = 1;
	level.friendlyfiredisabled = 1;
	precacheitem( "ak47" );
	precacheitem( "fraggrenade" );
	logstring( "crosshair" );
	level thread mission_start();
}

mission_start()
{
	// The start functions run at the end of the first frame and may still move the hero.
	wait 0.1;
	level.player.ignoreme = true;
	setthreatbiasgroups();
	spawn_mission_hero();
	thread squad();
	thread held();
	thread soldier_loop();
	thread hero_triggers();
	thread hero_uses();
	thread shots_heard();
	thread objective();
	thread hunt();
	thread test_log();
	if ( getdvarint( "cod4mod_test" ) >= 2 )
		thread test_bot();
}

setthreatbiasgroups()
{
	level.player setthreatbiasgroup( "axis" );
}

ally_spawner()
{
	// A plain ally first; the named ones have parts of their own.
	spawners = getspawnerteamarray( "allies" );
	best = undefined;
	best_score = 100000;
	for ( i = 0; i < spawners.size; i++ )
	{
		s = spawners[ i ];
		if ( !issubstr( s.classname, "actor" ) || issubstr( s.classname, "civ" ) || issubstr( s.classname, "vip" ) )
			continue;
		score = randomint( 10 );
		if ( isdefined( s.script_noteworthy ) )
			score += 100;
		if ( isdefined( s.targetname ) )
			score += 50;
		if ( isdefined( s.script_friendname ) )
			score += 200;
		if ( issubstr( s.classname, "price" ) || issubstr( s.classname, "hero" ) || issubstr( s.classname, "pilot" ) )
			score += 400;
		if ( score >= best_score )
			continue;
		best = s;
		best_score = score;
	}
	return best;
}

spawn_mission_hero()
{
	spawner = ally_spawner();
	hero = undefined;
	if ( isdefined( spawner ) )
	{
		keep_origin = spawner.origin;
		keep_count = spawner.count;
		keep_functions = spawner.spawn_functions;
		keep_name = spawner.script_noteworthy;
		keep_target = spawner.target;
		keep_forced = spawner.script_forcespawn;
		spawner.spawn_functions = undefined;
		spawner.script_noteworthy = undefined;
		spawner.target = undefined;
		level.spawning_hero = true;
		level.player setorigin( level.hero_spot - ( 0, 0, 34341 ) );
		for ( tries = 0; tries < 40 && !isdefined( hero ); tries++ )
		{
			spawner.origin = level.hero_spot + ( 0, 0, 4 );
			spawner.count = 1;
			hero = spawner stalingradspawn( true );
			if ( !isdefined( hero ) )
				wait 0.05;
		}
		spawner.origin = keep_origin;
		spawner.count = keep_count;
		spawner.spawn_functions = keep_functions;
		spawner.script_noteworthy = keep_name;
		spawner.target = keep_target;
	}
	if ( !isdefined( hero ) )
	{
		log_line( "NO HERO" );
		return;
	}
	level.player setorigin( level.hero_spot );
	log_line( "hero spawned at " + hero.origin + " as " + hero.classname + " " + hero.weapon );
	hero.script_noteworthy = "hero";
	hero.targetname = undefined;
	level.hero = hero;
	spawn_failed( hero );
	wait 0.1;
	level.spawning_hero = undefined;
	hero.name = "";
	hero setgoalpos( hero.origin );
	hero.fixednode = false;
	hero.grenadeammo = 0;
	hero.dropweapon = false;
	hero.a.disablelongdeath = true;
	hero.pacifist = false;
	hero.ignoreme = false;
	hero.ignoreall = false;
	hero thread keep_plain();
	hero sniper_life();
	hero.baseaccuracy = skill( 0.7, 1, 1.4, 1.8 );
	hero thread hero_hits();
	hero thread death_cause();
	hero thread mission_hero_death();
	hero thread mission_hero();
	hero thread hero_aim();
}

// The squad's orders by colour are not for him.
keep_plain()
{
	self endon( "death" );
	for ( ;; )
	{
		if ( isdefined( self.script_forcecolor ) )
			self disable_ai_color();
		wait 1;
	}
}

mission_hero_death()
{
	hero = self;
	spot = self.origin;
	while ( isalive( hero ) )
	{
		spot = hero.origin;
		wait 0.05;
	}
	level.hero = spawn( "script_origin", spot );
	level.hero.health = 100;
	if ( level.last_kill_by_player )
		finish( true, "You killed him" );
	else
		finish( true, "He is dead" );
}

mission_over()
{
	thread finish( false, "Their mission succeeded" );
}

// What the scripts call a failure (too slow, gone astray...) is not a death: the soldiers still have to kill him.
mission_failed()
{
	log_line( "mission failed, ignored" );
}

// Somewhere his squad only comes with the player's first steps.
squad()
{
	level endon( "enemy_over" );
	wait 4;
	if ( getaiarray( "allies" ).size > 1 )
		return;
	spawners = get_array_of_closest( level.hero.origin, getspawnerteamarray( "allies" ), undefined, 4 );
	for ( i = 0; i < spawners.size; i++ )
	{
		if ( distance( spawners[ i ].origin, level.hero.origin ) > 1500 || spawners[ i ].count < 1 )
			continue;
		log_line( "squad " + spawners[ i ].classname );
		spawners[ i ] stalingradspawn();
	}
}

// Five minutes at the same objective, alive: they have what they came for.
held()
{
	level endon( "enemy_over" );
	was = ( 0, 0, 0 );
	time = 0;
	for ( ;; )
	{
		wait 1;
		if ( !isdefined( level.obj_pos ) || !hero_alive() )
			continue;
		if ( distance( level.obj_pos, was ) > 100 )
		{
			was = level.obj_pos;
			time = 0;
		}
		if ( distance( level.hero.origin, node_at( was ) ) < 400 )
			time++;
		if ( time == 240 )
			iprintlnbold( "One minute left to stop them" );
		if ( time > 300 )
			finish( false, "They hold their objective" );
	}
}

// Goes from objective to objective: in short advances while there are enemies, straight on when it is quiet.
mission_hero()
{
	self endon( "death" );
	level endon( "enemy_over" );
	last = self.origin;
	best = 1000000;
	goal_was = ( 0, 0, 0 );
	better = gettime();
	hold_until = 0;
	tries = 0;
	self.goalheight = 120;
	for ( ;; )
	{
		wait 0.25;
		self.speed = vector_multiply( self.origin - last, 4 );
		last = self.origin;
		if ( gettime() - self.hit_time > 5000 && self.hp < self.hp_max )
			self.hp = min( self.hp_max, self.hp + self.hp_max * 0.02 );
		if ( isdefined( self.ridingvehicle ) )
			continue;
		goal = hero_goal();
		if ( !isdefined( goal ) )
			continue;
		if ( distance( goal, goal_was ) > 200 )
		{
			goal_was = goal;
			best = 1000000;
			better = gettime();
			tries = 0;
		}
		dist = distance( self.origin, goal );
		if ( dist < best - 40 )
		{
			best = dist;
			better = gettime();
		}
		self.ignoreall = !( spotted() || gettime() - self.hit_time < 8000 || gettime() < self.angry_until || self player_is_threat() );
		fight = isdefined( self.enemy ) && isalive( self.enemy ) && distance( self.enemy.origin, self.origin ) < 2000;
		if ( fight && gettime() > hold_until )
		{
			// Four seconds of shooting, five of moving up.
			if ( gettime() > hold_until + 5000 )
			{
				hold_until = gettime() + 4000;
				self.goalradius = 400;
				self setgoalpos( self.origin );
				continue;
			}
		}
		if ( gettime() < hold_until && fight )
			continue;
		self.goalradius = 48;
		self setgoalpos( goal );
		wait_for = 25000;
		if ( fight )
			wait_for = 60000;
		// No way there: somebody has to open it, or it is not for walking. Go on where nobody looks.
		if ( gettime() - better > wait_for )
		{
			better = gettime();
			tries++;
			if ( !self advance_to( goal, tries ) )
				better = gettime() - wait_for + 4000;
			best = distance( self.origin, goal );
		}
	}
}

hero_goal()
{
	if ( isdefined( level.follow_friend ) && isalive( level.follow_friend ) && !isdefined( level.obj_pos ) )
		return level.follow_friend.origin;
	friends = getaiarray( "allies" );
	best = undefined;
	if ( isdefined( level.obj_pos ) && distance( level.obj_pos, ( 0, 0, 0 ) ) > 1 )
	{
		// A long way: behind whoever of the squad is ahead.
		own = distance( self.origin, level.obj_pos );
		ahead = own - 250;
		if ( own > 2500 )
		{
			for ( i = 0; i < friends.size; i++ )
			{
				away = distance( friends[ i ].origin, level.obj_pos );
				if ( friends[ i ] == self || away >= ahead || distance( friends[ i ].origin, self.origin ) > 3000 || isdefined( friends[ i ].ridingvehicle ) )
					continue;
				ahead = away;
				best = friends[ i ];
			}
		}
		if ( isdefined( best ) && !isdefined( self.no_follow ) )
			return best.origin;
		return node_at( level.obj_pos );
	}
	for ( i = 0; i < friends.size; i++ )
	{
		if ( friends[ i ] != self && isdefined( friends[ i ].magic_bullet_shield ) )
			best = friends[ i ];
	}
	if ( isdefined( best ) )
		return best.origin;
	return undefined;
}

// AIs walk to nodes, objectives are often in the air.
node_at( spot )
{
	if ( isdefined( level.goal_spot ) && distance( level.goal_spot, spot ) < 1 )
		return level.goal_node;
	nodes = getallnodes();
	best = spot;
	best_away = 1000000;
	for ( i = 0; i < nodes.size; i++ )
	{
		away = distance( nodes[ i ].origin, spot );
		if ( away < best_away )
		{
			best_away = away;
			best = nodes[ i ].origin;
		}
	}
	level.goal_spot = spot;
	level.goal_node = best;
	return best;
}

advance_to( goal, tries )
{
	from = self.origin;
	if ( distance( from, goal ) < 120 )
	{
		use_around( 350 );
		return true;
	}
	nodes = getallnodes();
	best = undefined;
	best_score = 1000000;
	reach = 450 + 250 * tries;
	for ( i = 0; i < nodes.size; i++ )
	{
		away = distance( nodes[ i ].origin, from );
		if ( away < 150 || away > reach )
			continue;
		score = distance( nodes[ i ].origin, goal ) + abs( nodes[ i ].origin[ 2 ] - from[ 2 ] );
		if ( score >= best_score )
			continue;
		best = nodes[ i ].origin;
		best_score = score;
	}
	if ( !isdefined( best ) )
		return true;
	log_line( "hero goes on from " + from + " to " + best + " goal " + goal );
	keep = level.player.origin;
	if ( distance( keep, from ) < 900 && isdefined( level.soldier_active ) && sighttracepassed( level.player geteye(), self geteye(), false, undefined ) )
		return false;
	self stopanimscripted();
	self unlink();
	self force_to( best, vectortoangles( goal - best ) );
	thread march( from, best );
	self setgoalpos( self.origin );
	return true;
}

// The engine refuses to move an AI it believes to be in the player's sight; what he is tied to may move.
force_to( spot, angles )
{
	self teleport( spot, angles );
	if ( distance( self.origin, spot ) < 100 )
		return;
	tie = spawn( "script_origin", self.origin );
	self linkto( tie );
	tie.origin = spot + ( 0, 0, 2 );
	wait 0.1;
	self unlink();
	tie delete();
}

// Sets off what lies between.
march( from, to )
{
	level notify( "march" );
	level endon( "march" );
	if ( !isdefined( level.probe ) )
		level.probe = spawn( "script_origin", from );
	steps = int( distance( from, to ) / 40 ) + 1;
	for ( i = 0; i <= steps; i++ )
	{
		level.probe.origin = from + vector_multiply( to - from, i / steps ) + ( 0, 0, 30 );
		wait 0.1;
	}
	level.probe delete();
	level.probe = undefined;
}

// Things to be used on the way.
hero_uses()
{
	level endon( "enemy_over" );
	for ( ;; )
	{
		wait 0.5;
		if ( hero_alive() )
			use_around( 110 );
	}
}

use_around( reach )
{
	names = [];
	names[ 0 ] = "trigger_use";
	names[ 1 ] = "trigger_use_touch";
	for ( n = 0; n < names.size; n++ )
	{
		trigs = getentarray( names[ n ], "classname" );
		for ( i = 0; i < trigs.size; i++ )
		{
			if ( isdefined( trigs[ i ].hero_used ) && gettime() - trigs[ i ].hero_used < 8000 )
				continue;
			if ( distance( trigs[ i ].origin, level.hero.origin ) > reach && distance( trigs[ i ] getorigin(), level.hero.origin + ( 0, 0, 40 ) ) > reach && !( level.hero istouching( trigs[ i ] ) ) )
				continue;
			trigs[ i ].hero_used = gettime();
			log_line( "hero uses the trigger at " + trigs[ i ] getorigin() );
			trigs[ i ] notify( "trigger", level.hero );
		}
	}
	if ( !isdefined( level.use_objects ) )
		return;
	for ( i = 0; i < level.use_objects.size; i++ )
	{
		thing = level.use_objects[ i ];
		if ( !isdefined( thing ) || ( isdefined( thing.hero_used ) && gettime() - thing.hero_used < 8000 ) || distance( thing.origin, level.hero.origin ) > reach )
			continue;
		thing.hero_used = gettime();
		log_line( "hero uses the thing at " + thing.origin );
		thing notify( "trigger", level.hero );
	}
}

// What the soldiers' radio says: the shouting does it in these missions.
mission_radio()
{
}

// ---------------------------------------------------------------- the mission's objectives guide the hero

o_add( number, state, text, spot )
{
	log_line( "objective " + number + " " + state );
	if ( isdefined( spot ) )
		level.obj_pos = spot;
}

o_position( number, spot )
{
	if ( isdefined( spot ) )
		level.obj_pos = spot;
}

o_additional( number, index, spot )
{
	if ( isdefined( spot ) && distance( spot, ( 0, 0, 0 ) ) > 1 )
		level.obj_pos = spot;
}

o_none( a, b, c )
{
}

// ---------------------------------------------------------------- what only a player can do, for the AI in his place

p_none( a, b, c, d, e, f, g, h )
{
	return false;
}

p_zero( a, b )
{
	return 0;
}

p_angles()
{
	return self.angles;
}

p_height()
{
	return 60;
}

p_stance()
{
	if ( isdefined( self.a ) && isdefined( self.a.pose ) )
		return self.a.pose;
	return "stand";
}

p_weapon()
{
	if ( isdefined( level.hero.weapon ) )
		return level.hero.weapon;
	return "ak47";
}

p_weapons()
{
	list = [];
	list[ 0 ] = "ak47";
	return list;
}

p_setorigin( spot )
{
	log_line( "hero placed at " + spot );
	level.hero_spot = spot;
	if ( isplayer( self ) )
	{
		self setorigin( spot );
		return;
	}
	if ( isai( self ) )
	{
		// An AI in the player's sight is not moved.
		if ( !isdefined( level.soldier_active ) )
			level.player setorigin( spot - ( 0, 0, 34341 ) );
		self unlink();
		self teleport( spot, self.angles );
		self setgoalpos( spot );
	}
	else
		self.origin = spot;
}

p_setangles( angles )
{
	level.hero_angles = angles;
}

goal_text()
{
	if ( !isdefined( level.obj_pos ) )
		return "none";
	return level.obj_pos;
}

title( text )
{
	wait 0.05;
	black = newhudelem();
	black.horzalign = "fullscreen";
	black.vertalign = "fullscreen";
	black.foreground = true;
	black setshader( "black", 640, 480 );
	line = big_text( text, 0, 1.6, ( 0.8, 1, 0.8 ) );
	wait 4;
	black fadeovertime( 1.5 );
	black.alpha = 0;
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
	line destroy();
}

// Sneaking missions: the enemies' eyes are for the AI hero. (patch.py cuts this where there is no sneaking.)
stealth_player()
{
	while ( !isai( level.hero ) || !isdefined( level.hero.finished_spawning ) )
		wait 0.05;
	level.hero thread maps\_stealth_logic::stealth_ai_logic();
	level.hero._stealth_move_detection_cap = 100;
	log_line( "hero sneaks" );
}

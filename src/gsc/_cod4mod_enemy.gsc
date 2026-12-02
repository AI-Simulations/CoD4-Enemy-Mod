// Playing as the enemy soldiers against an AI sniper team. The mission's scripts are patched (tools/patch.py)
// to treat level.hero as the player. Started by them through init().
#include common_scripts\utility;
#include maps\_utility;

init( spawner )
{
	level.enemy_mode = true;
	level.hero_spot = level.player.origin;
	level.hero_angles = level.player.angles;
	random_start( spawner );
	level.player logstring( "axis" );
	level.player logstring( "keep_alive" );
	level.player.ignoreme = true;
	level.friendlyFireDisabled = 1;
	// A spawner makes one soldier per moment, and MacMillan comes first: until then something stands in for the hero.
	level.hero = spawn( "script_origin", level.hero_spot );
	level thread start( spawner );
}

start( spawner )
{
	wait 0.05;
	while ( !isdefined( level.price ) || !isdefined( level.price._stealth ) || !isdefined( level.price.finished_spawning ) )
		wait 0.05;
	if ( level.start_point == "default" )
	{
		level.price.goalradius = 48;
		level.price setgoalpos( level.price.origin );
		level.price allowedstances( "crouch" );
	}
	spawn_hero( spawner );
	logstring( "crosshair" );
	thread price_life();
	thread price_hides();
	thread probe_route();
	thread soldier_loop();
	thread hero_triggers();
	thread shots_heard();
	thread hunt();
	thread objective();
	thread radio();
	level.price.name = "";
	thread test_log();
	if ( getdvarint( "cod4mod_test" ) >= 2 )
		thread test_bot();
}

log_line( text )
{
	logstring( text );
}

skill( a, b, c, d )
{
	values = [];
	values[ 0 ] = a;
	values[ 1 ] = b;
	values[ 2 ] = c;
	values[ 3 ] = d;
	return values[ level.gameskill ];
}

// ---------------------------------------------------------------- the hero: the player's place in the mission

spawn_hero( spawner )
{
	hero = undefined;
	while ( !isdefined( hero ) )
	{
		spawner.origin = level.hero_spot + ( 0, 0, 4 );
		spawner.angles = ( 0, level.hero_angles[ 1 ], 0 );
		spawner.count = 1;
		hero = spawner stalingradspawn( true );
		if ( !isdefined( hero ) )
			wait 0.05;
	}
	log_line( "hero spawned at " + hero.origin );
	hero.script_noteworthy = "hero";
	stand_in = level.hero;
	level.hero = hero;
	stand_in delete();
	spawn_failed( hero );
	hero setgoalpos( hero.origin );
	hero.ref_node = spawn( "script_origin", hero.origin );
	hero.name = "";
	hero.animname = "generic";
	hero.fixednode = false;
	hero.ignoreall = true;
	hero.ignoreme = false;
	hero.grenadeammo = 0;
	hero.dropweapon = false;
	hero.a.disablelongdeath = true;
	hero disable_ai_color();
	hero setthreatbiasgroup( "allies" );
	hero sniper_life();
	hero thread maps\_stealth_logic::stealth_ai_logic();
	level.hero_stealth = hero._stealth;
	hero thread hero_hits();
	hero thread hero_death();
	hero thread hero_think();
	hero thread hero_aim();
}

sniper_life()
{
	self.baseaccuracy = skill( 0.4, 0.6, 0.9, 1.2 );
	self.hp_max = skill( 160, 220, 300, 400 );
	self.hp = self.hp_max;
	self.maxhealth = 1000000;
	self.health = 1000000;
	self.hit_time = 0;
	self.angry_until = 0;
}

hero_hits()
{
	self endon( "death" );
	for ( ;; )
	{
		self waittill( "damage", amount, attacker );
		by_player = isdefined( attacker ) && attacker == level.player;
		if ( by_player )
			loss = min( amount, 70 );
		else
			loss = min( amount, 80 ) * skill( 0.18, 0.14, 0.1, 0.07 );
		if ( isdefined( attacker ) && isdefined( attacker.classname ) && attacker.classname == "script_vehicle" )
			loss = loss * 0.3;
		self.hp -= loss;
		self.hit_time = gettime();
		self.health = self.maxhealth;
		log_line( "sniper hit " + amount + " hp " + self.hp );
		if ( by_player )
		{
			self.angry_until = gettime() + 8000;
			alert();
		}
		if ( self.hp <= 0 )
		{
			self.killed_by_player = by_player;
			level.last_kill_by_player = by_player;
			self notify( "killed" );
			if ( isdefined( self.magic_bullet_shield ) )
				self stop_magic_bullet_shield();
			self stopanimscripted();
			self.a.nodeath = false;
			self.allowdeath = true;
			self dodamage( self.health + 1000, self.origin );
			return;
		}
	}
}

// Two snipers: who is left takes over the other's part in the mission's scripts, so they never look at a dead man.
sniper_down( left, name )
{
	if ( !isdefined( left ) || !isalive( left ) )
	{
		if ( level.last_kill_by_player )
			thread finish( true, "You killed the last sniper" );
		else
			thread finish( true, "Your comrades killed the last sniper" );
		return;
	}
	log_line( "sniper down, one left: " + name );
	level.snipers_down = 1;
	iprintlnbold( "One sniper down. One left." );
	level notify( "one_down" );
}

death_cause()
{
	self waittill( "death", attacker, cause, weapon );
	by = "none";
	if ( isdefined( attacker ) && isdefined( attacker.classname ) )
		by = attacker.classname;
	if ( !isdefined( cause ) )
		cause = "none";
	log_line( "sniper died by " + by + " cause " + cause + " hp " + self.hp );
}

price_life()
{
	p = level.price;
	p sniper_life();
	p.dropweapon = false;
	p.a.disablelongdeath = true;
	p thread hero_hits();
	p thread death_cause();
	p thread price_regen();
	p thread price_gun();
	while ( isalive( p ) )
		wait 0.05;
	left = level.hero;
	if ( isdefined( level.snipers_down ) )
		left = undefined;
	if ( isdefined( left ) )
		level.price = left;
	sniper_down( left, "hero" );
}

price_regen()
{
	self endon( "death" );
	last = self.origin;
	while ( true )
	{
		wait 0.2;
		self.speed = vector_multiply( self.origin - last, 5 );
		last = self.origin;
		if ( gettime() - self.hit_time > 5000 && self.hp < self.hp_max )
			self.hp = min( self.hp_max, self.hp + self.hp_max * 0.02 );
	}
}

// MacMillan defends himself against the player's soldier.
price_gun()
{
	self endon( "death" );
	self thread hero_aim();
	angry = false;
	pushing = false;
	for ( ;; )
	{
		wait 0.2;
		if ( self player_is_threat() && distance( self.origin, level.player.origin ) < 250 )
			self.angry_until = gettime() + 3000;
		// A soldier in his way must not stop him.
		close = distance( self.origin, level.player.origin ) < 90;
		if ( close && !pushing )
			self pushplayer( true );
		else if ( !close && pushing )
			self pushplayer( false );
		pushing = close;
		fight = flag( "_stealth_spotted" ) || gettime() < self.angry_until;
		if ( fight )
			self.ignoreall = false;
		else if ( angry )
			self.ignoreall = true;
		if ( fight && !level.player.ignoreme )
			self.favoriteenemy = level.player;
		else if ( angry )
			self.favoriteenemy = undefined;
		angry = fight;
		if ( flag( "_stealth_spotted" ) && level.price == self && !self ent_flag( "_stealth_custom_anim" ) )
			self fight_moves();
	}
}

hero_death()
{
	hero = self;
	hero thread death_cause();
	while ( isalive( hero ) )
		wait 0.05;
	left = level.price;
	if ( isdefined( level.snipers_down ) )
		left = undefined;
	if ( isdefined( left ) )
		level.hero = left;
	sniper_down( left, "price" );
}

hero_escaped()
{
	finish( false, "The snipers reached the hotel" );
}

finish( won, text )
{
	if ( isdefined( level.enemy_over ) )
		return;
	level.enemy_over = true;
	level notify( "enemy_over" );
	log_line( "finish " + won + " " + text );
	level.player enableinvulnerability();
	level.missionfailed = true;
	radio_dialogue_stop();
	if ( won )
		big_text( "MISSION ACCOMPLISHED", -40, 2.5, ( 0.6, 1, 0.6 ) );
	else
		big_text( "MISSION FAILED", -40, 2.5, ( 1, 0.5, 0.4 ) );
	big_text( text, 0, 1.6, ( 1, 1, 1 ) );
	wait 7;
	logstring( "cmd:disconnect" );
}

big_text( text, y, scale, color )
{
	e = newhudelem();
	e.x = 0;
	e.y = y;
	e.alignx = "center";
	e.aligny = "middle";
	e.horzalign = "center";
	e.vertalign = "middle";
	e.font = "objective";
	e.fontscale = scale;
	e.color = color;
	e.sort = 10;
	e.foreground = true;
	e settext( text );
	return e;
}

// The engine only knows a player's speed.
velocity()
{
	if ( !isdefined( self.speed ) )
		return ( 0, 0, 0 );
	return self.speed;
}

hero_alive()
{
	return isdefined( level.hero ) && isalive( level.hero );
}

// Follows MacMillan and does as he does, hides when a soldier might see him, fights when stealth is gone.
hero_think()
{
	self endon( "death" );
	level endon( "enemy_over" );
	self.run_state = "";
	self.stance_state = "";
	far = 0;
	fighting = false;
	while ( !isdefined( level.price ) || !isdefined( level.price._stealth ) )
		wait 0.05;
	self thread hero_cover();
	// Where MacMillan walked, so the way to it is always open.
	crumbs = [];
	crumbs[ 0 ] = level.price.origin;
	idle = 0;
	threat_time = 0;
	threat_ignored = 0;
	last = self.origin;
	for ( ;; )
	{
		if ( level.price == self )
		{
			self lone_sniper();
			return;
		}
		wait 0.2;
		if ( level.price == self )
			continue;
		self.speed = vector_multiply( self.origin - last, 5 );
		last = self.origin;
		idle += 0.2;
		if ( distance( level.price.origin, crumbs[ crumbs.size - 1 ] ) > 30 && level.price.origin[ 2 ] > self.origin[ 2 ] - 250 )
		{
			crumbs[ crumbs.size ] = level.price.origin;
			idle = 0;
		}
		if ( crumbs.size > 4 )
		{
			for ( i = 1; i < crumbs.size; i++ )
				crumbs[ i - 1 ] = crumbs[ i ];
			crumbs[ crumbs.size - 1 ] = undefined;
		}
		if ( gettime() - self.hit_time > 5000 && self.hp < self.hp_max )
			self.hp = min( self.hp_max, self.hp + self.hp_max * 0.02 );
		dist = distance( self.origin, level.price.origin );
		if ( isdefined( self.crawling ) && dist < 900 )
			continue;
		if ( isdefined( self.crawling ) && !isdefined( self.crawl_late ) )
		{
			self.crawl_late = gettime() + 15000;
			continue;
		}
		if ( isdefined( self.crawling ) && gettime() < self.crawl_late )
			continue;
		self.crawling = undefined;
		near_threat = self player_is_threat();
		// A standoff that leads to nothing must not hold up the mission.
		if ( !near_threat )
			threat_time = 0;
		else
		{
			threat_time += 0.2;
			if ( threat_time > 8 )
				threat_ignored = gettime() + 20000;
		}
		if ( gettime() < threat_ignored && distance( self.origin, level.player.origin ) > 200 )
			near_threat = false;
		fight = flag( "_stealth_spotted" ) || near_threat || isdefined( self.order ) || gettime() < self.angry_until;
		if ( flag( "_stealth_spotted" ) != fighting )
		{
			fighting = !fighting;
			if ( fighting )
			{
				self stopanimscripted();
				self set_stance( "any" );
				self set_run( "" );
				self disable_cqbwalk();
			}
		}
		self.ignoreall = !( flag( "_stealth_spotted" ) || near_threat || gettime() < self.angry_until );
		// A patrol that steps on the hidden hero walks on; it is the player who has to find him.
		self.ignoreme = self.ignoreall && self.stance_state == "prone";
		// Interrupted while he crawls, MacMillan can fall through the ground.
		if ( level.price.origin[ 2 ] < crumbs[ crumbs.size - 1 ][ 2 ] - 250 && level.price.origin[ 2 ] < self.origin[ 2 ] - 250 )
		{
			log_line( "price fell to " + level.price.origin );
			level.price stopanimscripted();
			level.price teleport( self.origin, self.angles );
			level.price setgoalpos( self.origin );
		}
		if ( near_threat || gettime() < self.angry_until )
			self.favoriteenemy = level.player;
		else if ( flag( "_stealth_spotted" ) )
			self.favoriteenemy = undefined;
		// Left behind for good: catch up where nobody is looking.
		if ( dist > 900 )
			far++;
		else
			far = 0;
		if ( far > 60 && !fight )
		{
			spot = physicstrace( level.price.origin + ( 0, 0, 40 ) - vector_multiply( anglestoforward( level.price.angles ), 50 ), level.price.origin - ( 0, 0, 200 ) - vector_multiply( anglestoforward( level.price.angles ), 50 ) );
			log_line( "hero catches up from " + self.origin + " to " + spot );
			self notify( "crawl_over" );
			self stopanimscripted();
			self teleport( spot, level.price.angles );
			self setgoalpos( spot );
			far = 0;
		}
		if ( flag( "_stealth_spotted" ) )
		{
			self fight_moves();
			continue;
		}
		// The helicopter: lie still until it has passed, as MacMillan does.
		if ( flag( "graveyard_get_down" ) && !flag( "graveyard_hind_gone" ) && !flag( "graveyard_hind_down" ) )
		{
			self set_stance( "prone" );
			self.goalradius = 64;
			self setgoalpos( self.origin );
			continue;
		}
		if ( isdefined( self.order ) || near_threat )
		{
			self.goalradius = 64;
			self setgoalpos( self.origin );
			continue;
		}
		self.goalheight = 90;
		self.goalradius = 40;
		if ( isdefined( self.cover ) )
		{
			self setgoalpos( self.cover );
			if ( distance( self.origin, self.cover ) < 60 )
				self set_stance( "prone" );
			else
				self set_stance( "crouch" );
			continue;
		}
		// MacMillan may be waiting for the player: close up, then go a little ahead.
		if ( idle > 30 && level.price._stealth.logic.stance != "prone" )
		{
			ahead = anglestoforward( ( 0, level.price.angles[ 1 ], 0 ) );
			if ( isdefined( level.price.last_set_goalnode ) )
				ahead = anglestoforward( level.price.last_set_goalnode.angles );
			self setgoalpos( level.price.origin + vector_multiply( ahead, 130 ) );
		}
		else if ( idle > 3 )
		{
			self.goalradius = 80;
			self setgoalpos( level.price.origin );
		}
		else
			self setgoalpos( crumbs[ 0 ] );
		if ( dist > 260 )
			self set_run( "sprint" );
		else if ( dist < 170 )
			self set_run( "" );
		self set_stance( self wanted_stance( dist ) );
	}
}

wanted_stance( dist )
{
	stance = level.price._stealth.logic.stance;
	if ( dist > 450 )
		stance = "stand";
	if ( dist < 600 && level.price._stealth.logic.stance == "prone" )
		return "prone";
	if ( isdefined( level.hero_exposed ) && flag( level.hero_exposed ) )
		return "any";
	if ( player_watches( self, 1400 ) )
		return "prone";
	if ( player_watches( self, 3000 ) )
		return "crouch";
	guys = getaiarray( "axis" );
	for ( i = 0; i < guys.size; i++ )
	{
		if ( isdefined( guys[ i ].is_proxy ) )
			continue;
		away = distance( guys[ i ].origin, self.origin );
		if ( away > 1100 )
			continue;
		facing = vectordot( anglestoforward( guys[ i ].angles ), vectornormalize( self.origin - guys[ i ].origin ) );
		if ( facing < 0 && away > 200 )
			continue;
		if ( away < 600 )
			return "prone";
		stance = "crouch";
	}
	if ( stance == "stand" )
		return "any";
	return stance;
}

set_stance( stance )
{
	if ( self.stance_state == stance )
		return;
	self.stance_state = stance;
	if ( stance == "any" )
		self allowedstances( "stand", "crouch" );
	else
		self allowedstances( stance );
}

set_run( state )
{
	if ( self.run_state == state )
		return;
	self.run_state = state;
	if ( state == "sprint" )
	{
		self.moveplaybackrate = 1.2;
		self set_generic_run_anim( "sprint" );
	}
	else
	{
		self.moveplaybackrate = 1;
		self clear_run_anim();
	}
}

// ---------------------------------------------------------------- staying hidden

// Does the player's soldier look at him, with nothing in between?
player_watches( guy, range )
{
	if ( level.player.ignoreme || !isdefined( level.soldier_active ) )
		return false;
	to = guy.origin - level.player.origin;
	away = length( to );
	if ( away > range )
		return false;
	if ( away > 150 && vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( to ) ) < 0.75 )
		return false;
	return sighttracepassed( level.player geteye(), guy.origin + ( 0, 0, 35 ), false, undefined );
}

// How many soldiers have a line of sight to the place.
watchers( spot )
{
	seen = 0;
	guys = getaiarray( "axis" );
	for ( i = 0; i < guys.size; i++ )
	{
		if ( isdefined( guys[ i ].is_proxy ) || distance( guys[ i ].origin, spot ) > 3000 )
			continue;
		if ( sighttracepassed( guys[ i ] geteye(), spot + ( 0, 0, 40 ), false, undefined ) )
			seen++;
	}
	if ( isdefined( level.soldier_active ) && distance( level.player.origin, spot ) < 3500 && sighttracepassed( level.player geteye(), spot + ( 0, 0, 40 ), false, undefined ) )
		seen += 2;
	return seen;
}

nodes_around( spot, nearest, farthest, height )
{
	nodes = getallnodes();
	found = [];
	for ( i = 0; i < nodes.size; i++ )
	{
		away = distance( nodes[ i ].origin, spot );
		if ( away >= nearest && away <= farthest && abs( nodes[ i ].origin[ 2 ] - spot[ 2 ] ) < height )
			found[ found.size ] = nodes[ i ].origin;
	}
	return array_randomize( found );
}

// Out of everybody's sight, and not towards the player.
hidden_spot( nearest, farthest )
{
	spots = nodes_around( self.origin, nearest, farthest, 120 );
	best = undefined;
	best_away = 0;
	for ( i = 0; i < spots.size && i < 24; i++ )
	{
		if ( watchers( spots[ i ] ) )
			continue;
		away = distance( spots[ i ], level.player.origin );
		if ( isdefined( best ) && away <= best_away )
			continue;
		best = spots[ i ];
		best_away = away;
	}
	return best;
}

// Watched by the player's soldier, the hero slips behind something and waits there.
hero_cover()
{
	self endon( "death" );
	level endon( "enemy_over" );
	level endon( "one_down" );
	hides = 0;
	for ( ;; )
	{
		wait 0.5;
		if ( flag( "_stealth_spotted" ) || isdefined( self.order ) || isdefined( self.crawling ) || gettime() < self.angry_until )
			continue;
		if ( !player_watches( self, 3000 ) || distance( self.origin, level.price.origin ) > 700 )
			continue;
		spot = self hidden_spot( 60, 420 );
		if ( !isdefined( spot ) )
			continue;
		if ( distance( spot, level.price.origin ) > distance( self.origin, level.price.origin ) + 150 )
			continue;
		hides++;
		log_line( "hero takes cover at " + spot );
		self.cover = spot;
		for ( t = 0; t < 10; t += 0.5 )
		{
			wait 0.5;
			if ( flag( "_stealth_spotted" ) || gettime() < self.angry_until || isdefined( self.order ) || isdefined( self.crawling ) )
				break;
			if ( t > 4 && watchers( self.origin ) < 2 )
				break;
		}
		self.cover = undefined;
		wait 6;
		// Hiding must not hold up the mission for ever: then he creeps on under the soldier's eyes.
		if ( hides % 2 == 0 )
			wait 50;
	}
}

// MacMillan gets down and lies still while the player's soldier looks his way.
price_hides()
{
	level endon( "enemy_over" );
	level endon( "one_down" );
	p = level.price;
	p endon( "death" );
	for ( ;; )
	{
		wait 0.3;
		p.watched = undefined;
		if ( flag( "_stealth_spotted" ) || p ent_flag( "_stealth_custom_anim" ) || no_detours() || !player_watches( p, 2500 ) )
			continue;
		own = p ent_flag( "_stealth_stance_handler" );
		// On the move only: his scripted moments must run on.
		if ( !own && ( !isdefined( p.on_path ) || length( p velocity() ) < 40 ) )
			continue;
		log_line( "price hides" );
		if ( !own )
			p ent_flag_set( "_stealth_stance_handler" );
		for ( t = 0; t < 8 && !flag( "_stealth_spotted" ) && player_watches( p, 2500 ); t += 0.3 )
		{
			p.watched = true;
			wait 0.3;
		}
		p.watched = undefined;
		wait 1;
		if ( !own )
			p ent_flag_clear( "_stealth_stance_handler" );
		wait 8;
	}
}

// ---------------------------------------------------------------- routes

// Where the mission's timing needs MacMillan on his own way.
no_detours()
{
	if ( flag( "church_run_for_it_commit" ) || ( flag( "field_spawn" ) && !flag( "field_price_done" ) ) || ( flag( "dash" ) && !flag( "town" ) ) )
		return true;
	return flag( "graveyard_get_down" ) && !flag( "graveyard_hind_gone" ) && !flag( "graveyard_hind_down" );
}

// On his way to a node MacMillan sometimes goes another way round, the more so when the straight one can be seen.
detour( goal )
{
	if ( !isdefined( self ) || self != level.price || flag( "_stealth_spotted" ) || no_detours() || isdefined( level.snipers_down ) )
		return;
	from = self.origin;
	way = goal.origin - from;
	long = length( way );
	// On one level only: through buildings he takes the stairs he knows.
	if ( long < 350 || long > 3000 || abs( way[ 2 ] ) > 90 )
		return;
	straight = watchers( from + vector_multiply( way, 0.33 ) ) + watchers( from + vector_multiply( way, 0.66 ) );
	if ( !straight && randomint( 100 ) < 35 )
		return;
	spots = nodes_around( from + vector_multiply( way, 0.5 ), 0, long * 0.6, 90 );
	ahead = vectornormalize( way );
	best = undefined;
	best_seen = straight;
	if ( !straight )
		best_seen = 1;
	tried = 0;
	for ( i = 0; i < spots.size && tried < 14; i++ )
	{
		to = spots[ i ] - from;
		along = vectordot( to, ahead );
		side = length( to - vector_multiply( ahead, along ) );
		if ( along < long * 0.2 || along > long * 0.8 || side < 100 || side > 500 )
			continue;
		if ( distance( from, spots[ i ] ) + distance( spots[ i ], goal.origin ) > long * 1.5 )
			continue;
		tried++;
		seen = watchers( from + vector_multiply( to, 0.5 ) ) + watchers( spots[ i ] ) + watchers( spots[ i ] + vector_multiply( goal.origin - spots[ i ], 0.5 ) );
		if ( seen >= best_seen )
			continue;
		best = spots[ i ];
		best_seen = seen;
		if ( !seen )
			break;
	}
	if ( !isdefined( best ) )
		return;
	log_line( "detour from " + from + " over " + best + " to " + goal.origin + " seen " + best_seen + " instead of " + straight );
	radius = self.goalradius;
	self.goalradius = 48;
	self setgoalpos( best );
	last = self.origin;
	still = 0;
	for ( t = 0; t < 30 && still < 4; t += 0.2 )
	{
		wait 0.2;
		if ( distance( self.origin, best ) < 80 )
			break;
		if ( flag( "_stealth_spotted" ) )
			break;
		// Waiting for his partner is not being stuck.
		if ( distance( self.origin, last ) < 4 && !self ent_flag( "_stealth_stay_still" ) && distance( self.origin, level.hero.origin ) < 350 )
			still += 0.2;
		else
			still = 0;
		last = self.origin;
	}
	log_line( "detour over at " + int( distance( self.origin, best ) ) );
	self.goalradius = radius;
	level.probe_from = from;
	level.probe_to = goal.origin;
}

// The triggers on the way he did not take are set off when the snipers have passed them.
probe_route()
{
	level endon( "enemy_over" );
	level.probe = spawn( "script_origin", ( 0, 0, -20000 ) );
	for ( ;; )
	{
		wait 0.2;
		if ( !isdefined( level.probe_from ) )
			continue;
		from = level.probe_from;
		to = level.probe_to;
		level.probe_from = undefined;
		for ( t = 0; t < 40 && distance( level.hero.origin, to ) > 300; t += 0.5 )
			wait 0.5;
		step = vector_multiply( vectornormalize( to - from ), 40 );
		for ( n = int( distance( from, to ) / 40 ); n > 0; n-- )
		{
			level.probe.origin = from + ( 0, 0, 20 );
			from += step;
			wait 0.1;
		}
		level.probe.origin = ( 0, 0, -20000 );
	}
}

// The opening: the snipers start somewhere else every time.
random_start( spawner )
{
	if ( level.start_point != "default" )
		return;
	// The open ground south of the shed, all of it connected to MacMillan's way. The guards are far to the north.
	center = getent( "price_intro_path", "targetname" ).origin;
	nodes = getallnodes();
	spots = [];
	for ( i = 0; i < nodes.size; i++ )
	{
		o = nodes[ i ].origin;
		if ( distance( o, center ) < 1500 && o[ 1 ] < -11600 && o[ 0 ] < -8600 && abs( o[ 2 ] + 165 ) < 45 )
			spots[ spots.size ] = o;
	}
	if ( !spots.size )
		return;
	spot = spots[ randomint( spots.size ) ];
	level.hero_spot = spot + ( 80, 0, 10 );
	for ( i = 0; i < spots.size; i++ )
	{
		if ( distance( spots[ i ], spot ) > 50 && distance( spots[ i ], spot ) < 260 )
			level.hero_spot = spots[ i ];
	}
	spawner.origin = spot + ( 0, 0, 4 );
	log_line( "snipers start at " + spot + " and " + level.hero_spot );
}

// Where on MacMillan's way the snipers join it.
join_path( node )
{
	goal = getnode( "price_intro_holdup", "targetname" ).origin;
	level.probe_from = node.origin;
	level.probe_to = goal;
	while ( isdefined( node.target ) && distance( node.origin, goal ) > distance( self.origin, goal ) - 100 )
		node = getent( node.target, "targetname" );
	log_line( "price joins his way at " + node.origin );
	return node;
}

// The last sniper has no one to follow: he keeps out of sight, moves on when it is quiet, and fights when found.
lone_sniper()
{
	log_line( "the hero is alone" );
	self.cover = undefined;
	self.crawling = undefined;
	self.order = undefined;
	self stopanimscripted();
	self disable_cqbwalk();
	self.goalheight = 90;
	next = 0;
	spot = self.origin;
	last = self.origin;
	for ( ;; )
	{
		wait 0.2;
		self.speed = vector_multiply( self.origin - last, 5 );
		last = self.origin;
		if ( gettime() - self.hit_time > 5000 && self.hp < self.hp_max )
			self.hp = min( self.hp_max, self.hp + self.hp_max * 0.02 );
		fight = flag( "_stealth_spotted" ) || self player_is_threat() || gettime() < self.angry_until;
		self.ignoreall = !fight;
		self.ignoreme = !fight && self.stance_state == "prone";
		if ( fight && isdefined( level.soldier_active ) && distance( self.origin, level.player.origin ) < 1500 )
			self.favoriteenemy = level.player;
		else
			self.favoriteenemy = undefined;
		if ( fight )
		{
			self set_stance( "any" );
			self fight_moves();
			next = 0;
			continue;
		}
		if ( gettime() > next )
		{
			place = self hidden_spot( 250, 1100 );
			if ( isdefined( place ) )
				spot = place;
			log_line( "lone sniper goes to " + spot );
			next = gettime() + randomintrange( 12000, 28000 );
		}
		self.goalradius = 60;
		self setgoalpos( spot );
		if ( fight )
			self set_stance( "any" );
		else if ( distance( self.origin, spot ) < 90 )
			self set_stance( "prone" );
		else if ( player_watches( self, 2500 ) )
			self set_stance( "crouch" );
		else
			self set_stance( "any" );
	}
}

// A player soldier this close who looks at the hero is shot before he can raise the alarm.
player_is_threat()
{
	if ( level.player.ignoreme || !isdefined( level.soldier_active ) )
		return false;
	away = distance( level.player.origin, self.origin );
	if ( away > 450 )
		return false;
	facing = vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( self.origin - level.player.origin ) );
	if ( facing < 0.6 && away > 120 )
		return false;
	return sighttracepassed( self geteye(), level.player geteye(), false, undefined );
}

// The hero aims at the player like a player does: short bursts at whoever was in sight for his reaction time.
hero_aim()
{
	self endon( "death" );
	level endon( "enemy_over" );
	seen = 0;
	for ( ;; )
	{
		wait skill( 0.9, 0.6, 0.4, 0.28 ) * randomfloatrange( 0.7, 1.3 );
		if ( self.ignoreall || self.weapon == "none" || isdefined( self.crawling ) )
		{
			seen = 0;
			continue;
		}
		if ( !self aims_at_player() )
		{
			seen = 0;
			guy = self.enemy;
			if ( isdefined( guy ) && isalive( guy ) && guy != level.player && !isdefined( guy.is_proxy ) && self cansee( guy ) && randomint( 100 ) < 50 )
				magicbullet( self.weapon, self gettagorigin( "tag_flash" ), guy getshootatpos() );
			continue;
		}
		if ( !seen )
			seen = gettime();
		if ( gettime() - seen < skill( 1600, 1000, 650, 400 ) )
			continue;
		from = self gettagorigin( "tag_flash" );
		at = level.player geteye() - ( 0, 0, 8 );
		off = distance( from, at ) * skill( 0.07, 0.05, 0.035, 0.02 );
		at += ( randomfloatrange( 0 - off, off ), randomfloatrange( 0 - off, off ), randomfloatrange( 0 - off, off ) );
		// Nobody hits every time: less so a runner, somebody low, far away or just come into sight.
		miss = skill( 45, 30, 18, 8 ) + distance( from, at ) * 0.012;
		if ( length( level.player getvelocity() ) > 120 )
			miss += 18;
		if ( level.player getstance() != "stand" )
			miss += 10;
		if ( gettime() - seen < 1500 )
			miss += 10;
		if ( randomint( 100 ) < miss )
		{
			side = anglestoright( vectortoangles( at - from ) );
			aside = randomfloatrange( 28, 70 );
			if ( randomint( 2 ) )
				aside = 0 - aside;
			at = level.player geteye() + vector_multiply( side, aside ) + ( 0, 0, randomfloatrange( -25, 18 ) );
			log_line( "sniper misses" );
		}
		else
			log_line( "sniper shot" );
		magicbullet( self.weapon, from, at + vector_multiply( at - from, 0.5 ) );
	}
}

aims_at_player()
{
	if ( level.player.ignoreme || !isdefined( level.soldier_active ) )
		return false;
	to = level.player.origin - self.origin;
	away = length( to );
	if ( away > 2500 )
		return false;
	if ( away > 250 && vectordot( anglestoforward( self.angles ), vectornormalize( to ) ) < 0.4 )
		return false;
	return sighttracepassed( self geteye(), level.player geteye() - ( 0, 0, 10 ), false, undefined );
}

// The mission waits for the player to shoot somebody: the patched scripts order it here. "count" 0 means all.
order( value, key, count, delay )
{
	level.hero thread order_thread( value, key, count, delay );
}

order_thread( value, key, count, delay )
{
	self endon( "death" );
	level endon( "enemy_over" );
	if ( isdefined( delay ) )
		wait delay;
	self notify( "new_order" );
	self endon( "new_order" );
	log_line( "order " + value );
	killed = 0;
	waited = 0;
	while ( !flag( "_stealth_spotted" ) )
	{
		guys = getaiarray( "axis" );
		target = undefined;
		for ( i = 0; i < guys.size; i++ )
		{
			name = guys[ i ].script_noteworthy;
			if ( key == "order_name" )
				name = guys[ i ].order_name;
			if ( !isdefined( name ) || name != value || !isalive( guys[ i ] ) )
				continue;
			if ( !isdefined( target ) || isdefined( target.is_proxy ) )
				target = guys[ i ];
		}
		if ( !isdefined( target ) || ( count && killed >= count ) )
			break;
		self.order = target;
		waited++;
		// The player's own soldier: shoot at him, but the mission does not wait for that for ever.
		if ( isdefined( target.is_proxy ) )
		{
			self.angry_until = gettime() + 1000;
			if ( waited > 50 )
			{
				detach_proxy( target );
				killed++;
				waited = 0;
			}
			wait 0.5;
			continue;
		}
		self enable_cqbwalk();
		self cqb_aim( target );
		wait 0.5;
		if ( !isalive( target ) )
			continue;
		clear = bullettracepassed( self geteye(), target.origin + ( 0, 0, 45 ), false, undefined );
		// From where he stands he may have no line of fire; after a while he takes the shot anyway.
		if ( ( clear && waited > 2 ) || waited > 30 )
		{
			// One spare moment for targets that stand together.
			magicbullet( self.weapon, self gettagorigin( "tag_flash" ), target getshootatpos() );
			wait 0.05;
			if ( isalive( target ) )
			{
				target.magic_shot = true;
				target dodamage( target.health + 300, self.origin, self );
			}
			if ( !isdefined( level.guards_shot ) )
				level.guards_shot = 0;
			level.guards_shot++;
			log_line( "hero shot " + value + " clear " + clear );
			killed++;
			waited = 0;
			wait 0.6;
		}
	}
	self.order = undefined;
	self cqb_aim( undefined );
	self disable_cqbwalk();
}

// Under the trucks there are no paths: the hero crawls the way MacMillan crawls.
crawl( node )
{
	if ( level.hero != level.price )
		level.hero thread crawl_thread( node );
}

crawl_thread( node )
{
	self endon( "death" );
	self endon( "crawl_over" );
	level endon( "enemy_over" );
	self.crawling = true;
	self.crawl_late = undefined;
	self.ignoreall = true;
	self.favoriteenemy = undefined;
	self set_run( "" );
	self allowedstances( "stand", "crouch", "prone" );
	self thread crawl_end();
	wait 4;
	if ( flag( "_stealth_spotted" ) )
		return;
	log_line( "hero crawls" );
	self maps\scoutsniper_code::crawl_path( node );
}

crawl_end()
{
	self endon( "death" );
	flag_wait_any( "_stealth_spotted", "dash_hero_up" );
	self notify( "crawl_over" );
	self notify( "stop_crawl_anim" );
	self notify( "crawl_anim" );
	self stopanimscripted();
	self.crawling = undefined;
	self.stance_state = "";
	log_line( "hero gets up" );
}

// The engine only lets players set off most triggers, so the hero's are set off here.
hero_triggers()
{
	level endon( "enemy_over" );
	names = [];
	names[ 0 ] = "trigger_multiple";
	names[ 1 ] = "trigger_radius";
	names[ 2 ] = "trigger_once";
	trigs = [];
	for ( n = 0; n < names.size; n++ )
	{
		found = getentarray( names[ n ], "classname" );
		for ( i = 0; i < found.size; i++ )
		{
			if ( isdefined( found[ i ].ambient ) )
				continue;
			if ( isdefined( found[ i ].targetname ) && issubstr( found[ i ].targetname, "radiation" ) )
				continue;
			flags = 0;
			if ( isdefined( found[ i ].spawnflags ) )
				flags = found[ i ].spawnflags;
			// 8: not for the player.
			if ( flags & 8 )
				continue;
			found[ i ].hero_once = ( flags & 64 ) != 0;
			trigs[ trigs.size ] = found[ i ];
		}
	}
	log_line( "hero triggers " + trigs.size );
	for ( ;; )
	{
		wait 0.1;
		if ( !hero_alive() )
			return;
		for ( i = 0; i < trigs.size; i++ )
		{
			trig = trigs[ i ];
			if ( !isdefined( trig ) || ( isdefined( trig.hero_done ) && trig.hero_done ) || !( level.hero istouching( trig ) || ( isdefined( level.probe ) && level.probe istouching( trig ) ) ) )
				continue;
			if ( trig.hero_once )
				trig.hero_done = true;
			trig notify( "trigger", level.hero );
		}
	}
}

// ---------------------------------------------------------------- the player: one soldier after the other

soldier_loop()
{
	level endon( "enemy_over" );
	level.player disableweapons();
	watch( true );
	while ( !isdefined( level.price ) )
		wait 0.05;
	flag_wait( "initial_setup_done" );
	// The whole first group is there before one of them is drawn.
	if ( level.start_point == "default" )
		wait 6.5;
	empty = 0;
	for ( ;; )
	{
		guy = pick_soldier();
		if ( !isdefined( guy ) )
		{
			watch( true );
			wait 0.25;
			empty += 0.25;
			// Nobody left around here: a reinforcement arrives, out of the snipers' sight.
			if ( empty < 4 )
				continue;
			spot = reinforcement_spot();
			if ( !isdefined( spot ) )
				continue;
			empty = 0;
			become( undefined, spot );
		}
		else
		{
			empty = 0;
			become( guy, undefined );
		}
		live();
	}
}

pick_soldier()
{
	guys = getaiarray( "axis" );
	best = undefined;
	best_score = 0;
	for ( i = 0; i < guys.size; i++ )
	{
		guy = guys[ i ];
		if ( !isalive( guy ) || isdefined( guy.is_proxy ) || isdefined( guy.ridingvehicle ) || isdefined( guy.magic_bullet_shield ) || isdefined( guy.delayeddeath ) && guy.delayeddeath )
			continue;
		if ( !isdefined( guy.finished_spawning ) || !isdefined( guy.weapon ) || guy.weapon == "none" || guy.health <= 0 )
			continue;
		away = distance( guy.origin, level.hero.origin );
		if ( away > 4000 && ( isdefined( level.had_soldier ) || away > 7000 ) )
			continue;
		score = abs( away - 1100 ) + randomint( 500 );
		if ( !isdefined( level.had_soldier ) )
			score = randomint( 1000 );
		if ( !isdefined( best ) || score < best_score )
		{
			best = guy;
			best_score = score;
		}
	}
	return best;
}

reinforcement_spot()
{
	nodes = getallnodes();
	best = undefined;
	for ( tries = 0; tries < 60; tries++ )
	{
		node = nodes[ randomint( nodes.size ) ];
		away = distance( node.origin, level.hero.origin );
		if ( away < 700 || away > 2000 || abs( node.origin[ 2 ] - level.hero.origin[ 2 ] ) > 300 )
			continue;
		if ( sighttracepassed( node.origin + ( 0, 0, 50 ), level.hero geteye(), false, undefined ) )
			continue;
		return node.origin;
	}
	return undefined;
}

// Can a man standing here walk anywhere?
boxed_in( spot )
{
	from = spot + ( 0, 0, 20 );
	free = 0;
	for ( yaw = 0; yaw < 360; yaw += 45 )
	{
		end = playerphysicstrace( from, from + vector_multiply( anglestoforward( ( 0, yaw, 0 ) ), 40 ) );
		if ( distance( end, from ) > 30 )
			free++;
	}
	return free < 2;
}

// The place itself, or the nearest one from which the player can walk: soldiers also sit in chairs and lean on things.
open_spot( spot, skip )
{
	if ( !isdefined( skip ) && !boxed_in( spot + ( 0, 0, 4 ) ) && !crowded( spot ) )
		return spot;
	nodes = get_array_of_closest( spot, getallnodes(), undefined, 60 );
	for ( i = 0; i < nodes.size; i++ )
	{
		if ( isdefined( skip ) && distance( nodes[ i ].origin, spot ) < skip )
			continue;
		if ( !boxed_in( nodes[ i ].origin + ( 0, 0, 4 ) ) && !crowded( nodes[ i ].origin ) )
			return nodes[ i ].origin;
	}
	return spot;
}

// The first soldier starts far behind his group.
first_spot( spot )
{
	if ( level.start_point != "default" )
		return spot;
	// The road on this side of the church: more than half a minute's walk from the snipers, who set out now.
	nodes = getallnodes();
	spots = [];
	for ( i = 0; i < nodes.size; i++ )
	{
		o = nodes[ i ].origin;
		if ( distance( o, ( -10700, -5900, -125 ) ) < 700 && o[ 0 ] < -10350 && o[ 1 ] < -5400 && distance( o, level.hero.origin ) > 6000 && distance( o, level.price.origin ) > 6000 )
			spots[ spots.size ] = o;
	}
	spots = array_randomize( spots );
	for ( i = 0; i < spots.size && i < 60; i++ )
	{
		if ( boxed_in( spots[ i ] ) || crowded( spots[ i ] ) )
			continue;
		log_line( "first soldier starts " + int( distance( spots[ i ], level.hero.origin ) ) + " away" );
		return spots[ i ];
	}
	return spot;
}

crowded( spot )
{
	guys = getaiarray();
	for ( i = 0; i < guys.size; i++ )
	{
		if ( !isdefined( guys[ i ].is_proxy ) && distance( guys[ i ].origin, spot ) < 45 )
			return true;
	}
	return false;
}

// The soldier stays alive, hidden and out of the world, so the mission counts him as long as the player lives.
become( guy, spot )
{
	p = level.player;
	weapon = "ak47";
	angles = vectortoangles( level.hero.origin - p.origin );
	if ( isdefined( guy ) )
	{
		spot = guy.origin;
		angles = guy.angles;
		weapon = guy.weapon;
		level.proxy = guy;
		guy.is_proxy = true;
		guy.proxy_health = guy.health;
		guy.maxhealth = 1000000;
		guy.health = 1000000;
		guy.a.disablelongdeath = true;
		guy.ignoreall = true;
		guy.ignoreme = true;
		guy hide();
		guy.proxy_anchor = spawn( "script_origin", guy.origin );
		guy linkto( guy.proxy_anchor );
		guy.proxy_anchor.origin = guy.origin - ( 0, 0, 1500 );
	}
	else
		angles = vectortoangles( level.hero.origin - spot );
	if ( isdefined( guy ) && !isdefined( level.had_soldier ) )
		spot = first_spot( spot );
	level.had_soldier = true;
	if ( getdvarint( "cod4mod_test" ) >= 2 )
		weapon = "ak47";
	spot = open_spot( spot );
	watch( false );
	wait 0.05;
	p freezecontrols( false );
	p allowstand( true );
	p allowcrouch( true );
	p allowprone( true );
	p setstance( "stand" );
	p setorigin( spot + ( 0, 0, 4 ) );
	p setplayerangles( ( 0, angles[ 1 ], 0 ) );
	p takeallweapons();
	p giveweapon( weapon );
	p givemaxammo( weapon );
	p giveweapon( "fraggrenade" );
	p enableweapons();
	p switchtoweapon( weapon );
	p.health = p.maxhealth;
	p.maxvisibledist = 8192;
	log_line( "player becomes soldier at " + spot + " with " + weapon + " proxy " + isdefined( guy ) );
	level.soldier_active = true;
	level.soldier_shot = undefined;
	level thread spawn_protection();
	level thread soldier_health();
}

// A soldier like the others, and nothing heals: a bullet in the head kills him. In the body it takes 3, 2, 1, 1
// by difficulty, in the legs 4, 3, 2, 1.
soldier_health()
{
	level endon( "soldier_lost" );
	level endon( "enemy_over" );
	p = level.player;
	left = 100;
	for ( ;; )
	{
		p waittill( "damage", amount, attacker, direction, point, type );
		if ( p.ignoreme || amount <= 0 )
			continue;
		bullet = isdefined( type ) && issubstr( type, "BULLET" );
		if ( bullet && isdefined( point ) )
		{
			tall = p geteye()[ 2 ] - p.origin[ 2 ];
			where = "body";
			if ( distance( point, p geteye() ) < 14 )
				where = "head";
			else if ( p getstance() != "prone" && point[ 2 ] < p.origin[ 2 ] + tall * 0.4 )
				where = "legs";
			if ( where == "head" )
				left = 0;
			else if ( where == "body" )
				left -= skill( 34, 50, 100, 100 );
			else
				left -= skill( 25, 34, 50, 100 );
			log_line( "soldier shot in the " + where + " difficulty " + level.gameskill );
		}
		else
			left -= max( amount, 10 ) * skill( 0.8, 1, 1.5, 2 );
		log_line( "soldier hit " + amount + " type " + type + " left " + left );
		if ( left <= 0 )
		{
			level.soldier_shot = true;
			return;
		}
	}
}

spawn_protection()
{
	level endon( "soldier_lost" );
	level.player enableinvulnerability();
	wait 1.5;
	level.player disableinvulnerability();
	level.player.ignoreme = false;
}

// Until this soldier is dead, or the mission has gone on without him.
live()
{
	level endon( "enemy_over" );
	p = level.player;
	anchor = undefined;
	if ( isdefined( level.proxy ) )
		anchor = level.proxy.proxy_anchor;
	behind = 0;
	stuck = 0;
	misplaced = 0;
	begin = distance( p.origin, level.hero.origin );
	for ( ;; )
	{
		wait 0.05;
		if ( p.health <= 1 || isdefined( level.soldier_shot ) )
			break;
		if ( hero_alive() && distance( p.origin, level.hero.origin ) > max( 4500, begin + 800 ) )
			behind += 0.05;
		else
			behind = 0;
		// The mission's animations may bring the hidden soldier back up: then he is out of the world for good.
		if ( isdefined( level.proxy ) && isdefined( anchor ) && isalive( level.proxy ) && distance( level.proxy.origin, anchor.origin ) > 300 )
			misplaced += 0.05;
		else
			misplaced = 0;
		if ( misplaced > 0.5 )
		{
			log_line( "proxy let go at " + level.proxy.origin );
			thread detach_proxy( level.proxy );
			misplaced = 0;
		}
		// Furniture or comrades all around: step out of it.
		if ( p getstance() == "stand" && boxed_in( p.origin ) )
			stuck += 0.05;
		else
			stuck = 0;
		if ( stuck > 1 )
		{
			stuck = 0;
			log_line( "player was stuck at " + p.origin );
			p setorigin( open_spot( p.origin, 30 ) + ( 0, 0, 4 ) );
		}
		if ( behind > 20 && !flag( "_stealth_spotted" ) )
		{
			iprintln( "The snipers moved on" );
			break;
		}
	}
	level.soldier_active = undefined;
	level notify( "soldier_lost" );
	dead = p.health <= 1 || isdefined( level.soldier_shot );
	p enableinvulnerability();
	p.ignoreme = true;
	p.health = p.maxhealth;
	log_line( "soldier lost dead " + dead );
	if ( isdefined( level.proxy ) )
	{
		if ( dead )
			detach_proxy( level.proxy );
		else
			free_proxy( level.proxy );
	}
	if ( isdefined( anchor ) )
		anchor delete();
	if ( dead )
	{
		p shellshock( "default", 1 );
		iprintlnbold( "Soldier lost" );
		p disableweapons();
		wait 1;
	}
	p disableinvulnerability();
}

// The soldier behind the player dies for the mission.
detach_proxy( guy )
{
	if ( isdefined( level.proxy ) && level.proxy == guy )
		level.proxy = undefined;
	if ( !isdefined( guy ) )
		return;
	anchor = guy.proxy_anchor;
	if ( isalive( guy ) )
	{
		guy notify( "_stealth_stop_corpse_logic" );
		guy.a.nodeath = true;
		guy unlink();
		guy dodamage( guy.health + 500, guy.origin );
	}
	if ( isdefined( anchor ) )
		anchor delete();
	wait 0.05;
	if ( isdefined( guy ) )
		guy delete();
}

// Back into the world where the player leaves him.
free_proxy( guy )
{
	level.proxy = undefined;
	anchor = guy.proxy_anchor;
	guy.is_proxy = undefined;
	guy unlink();
	// The game does not teleport anybody the player can see.
	spot = level.player.origin;
	level.player setorigin( spot - ( 0, 0, 34341 ) );
	guy teleport( spot, level.player.angles );
	level.player setorigin( spot );
	guy show();
	guy.maxhealth = guy.proxy_health;
	guy.health = guy.proxy_health;
	guy.ignoreall = false;
	guy.ignoreme = false;
	if ( isdefined( anchor ) )
		anchor delete();
}

// With no soldier to play, the player watches the hero from behind.
watch( on )
{
	p = level.player;
	if ( on == isdefined( level.watch_spot ) )
		return;
	if ( !on )
	{
		level notify( "watch_end" );
		level thread black_out( false );
		p unlink();
		level.watch_spot delete();
		p.ignoreme = true;
		p show();
		return;
	}
	level thread black_out( true );
	p disableweapons();
	p takeallweapons();
	p.ignoreme = true;
	level.watch_spot = spawn( "script_origin", p.origin );
	p playerlinkto( level.watch_spot );
	p hide();
	level thread watch_move();
}

// Between two soldiers there is nothing to see: the view is next to the one they look for.
black_out( on )
{
	level notify( "black_out" );
	level endon( "black_out" );
	if ( !isdefined( level.black ) )
	{
		if ( !on )
			return;
		level.black = newhudelem();
		level.black.horzalign = "fullscreen";
		level.black.vertalign = "fullscreen";
		level.black.sort = -2;
		level.black setshader( "black", 640, 480 );
		level.black.alpha = 0;
	}
	if ( on )
	{
		level.black fadeovertime( 0.2 );
		level.black.alpha = 1;
		return;
	}
	wait 0.3;
	level.black fadeovertime( 0.7 );
	level.black.alpha = 0;
}

watch_move()
{
	level endon( "watch_end" );
	level endon( "enemy_over" );
	for ( ;; )
	{
		hero = level.hero;
		back = anglestoforward( ( 0, hero.angles[ 1 ], 0 ) );
		eye = hero.origin + ( 0, 0, 60 );
		want = eye - vector_multiply( back, 120 ) + ( 0, 0, 25 );
		trace = bullettrace( eye, want, false, hero );
		spot = trace[ "position" ] + vector_multiply( back, 8 ) - ( 0, 0, 60 );
		level.watch_spot moveto( spot, 0.15 );
		look = vectortoangles( eye - ( spot + ( 0, 0, 60 ) ) );
		level.player setplayerangles( look );
		wait 0.1;
	}
}

// ---------------------------------------------------------------- alarm and radio

// Everybody knows where the snipers are.
alert()
{
	if ( !hero_alive() )
		return;
	if ( !flag( "_stealth_spotted" ) )
		log_line( "alarm by the player" );
	flag_set( "_stealth_spotted" );
	spotted_at( level.hero, 100 );
	guys = getaiarray( "axis" );
	for ( i = 0; i < guys.size; i++ )
	{
		if ( isdefined( guys[ i ].is_proxy ) || distance( guys[ i ].origin, level.hero.origin ) > 2500 )
			continue;
		guys[ i ].ignoreall = false;
		guys[ i ].favoriteenemy = level.hero;
	}
}

// Shots at a hero in sight raise the alarm even when they miss.
shots_heard()
{
	level endon( "enemy_over" );
	last = 0;
	for ( ;; )
	{
		wait 0.1;
		if ( !isdefined( level.soldier_active ) || !hero_alive() )
			continue;
		clip = level.player getcurrentweaponclipammo();
		fired = clip < last && level.player attackbuttonpressed();
		last = clip;
		if ( !fired )
			continue;
		target = level.hero;
		if ( isdefined( level.price ) && isalive( level.price ) && vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( level.price.origin - level.player.origin ) ) > vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( level.hero.origin - level.player.origin ) ) )
			target = level.price;
		to = target.origin - level.player.origin;
		if ( length( to ) > 3000 || vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( to ) ) < 0.9 )
			continue;
		if ( sighttracepassed( level.player geteye(), target geteye(), false, undefined ) )
		{
			target.angry_until = gettime() + 5000;
			alert();
		}
	}
}

// Shoot and move: in a fight a sniper never stays long where he was seen.
fight_moves()
{
	if ( !isdefined( self.fight_next ) )
		self.fight_next = 0;
	hit = self.hit_time > 0 && gettime() - self.hit_time < 400;
	if ( gettime() < self.fight_next && !( hit && self.fight_next - gettime() > 2500 ) )
		return;
	// Hit by somebody in his sight: he mostly shoots back before he moves.
	if ( hit && self.ignoreall == false && isdefined( level.soldier_active ) && randomint( 100 ) < 65 && sighttracepassed( self geteye(), level.player geteye(), false, undefined ) )
	{
		self.favoriteenemy = level.player;
		self.goalradius = 48;
		self setgoalpos( self.origin );
		self.fight_next = gettime() + randomintrange( 2600, 4200 );
		log_line( "sniper stands and shoots" );
		return;
	}
	self.fight_next = gettime() + randomintrange( 4500, 9000 );
	if ( hit )
		self.fight_next = gettime() + 2400;
	partner = level.hero;
	if ( partner == self )
		partner = level.price;
	spots = nodes_around( self.origin, 130, 700, 110 );
	best = undefined;
	best_score = 1000000;
	for ( i = 0; i < spots.size && i < 14; i++ )
	{
		score = watchers( spots[ i ] ) * 250 + randomint( 200 );
		if ( partner != self )
			score += max( 0, distance( spots[ i ], partner.origin ) - 500 );
		away = distance( spots[ i ], level.player.origin );
		if ( isdefined( level.soldier_active ) && away < 700 )
			score += 700 - away;
		if ( score >= best_score )
			continue;
		best = spots[ i ];
		best_score = score;
	}
	if ( !isdefined( best ) )
		return;
	log_line( "sniper moves to " + best );
	self.goalheight = 90;
	self.goalradius = 48;
	self setgoalpos( best );
}

// ---------------------------------------------------------------- the soldiers' hunt

// Where the snipers were last seen or heard, by whom does not matter: they have radios.
spotted_at( guy, error )
{
	level.seen_spot = guy.origin + ( ( randomfloat( 2 ) - 1 ) * error, ( randomfloat( 2 ) - 1 ) * error, 0 );
	level.seen_time = gettime();
	level.seen_way = guy velocity();
}

hunt()
{
	level endon( "enemy_over" );
	level.seen_time = -100000;
	for ( ;; )
	{
		wait 0.5;
		if ( !flag( "_stealth_spotted" ) && gettime() - level.seen_time > 45000 )
			continue;
		guys = getaiarray( "axis" );
		for ( i = 0; i < guys.size; i++ )
		{
			if ( !can_hunt( guys[ i ] ) )
				continue;
			if ( isalive( level.hero ) && guys[ i ] cansee( level.hero ) )
				spotted_at( level.hero, 0 );
			else if ( isalive( level.price ) && guys[ i ] cansee( level.price ) )
				spotted_at( level.price, 0 );
		}
		if ( isalive( level.hero ) && player_watches( level.hero, 2500 ) )
			spotted_at( level.hero, 0 );
		else if ( isalive( level.price ) && player_watches( level.price, 2500 ) )
			spotted_at( level.price, 0 );
		if ( gettime() - level.seen_time > 45000 )
			continue;
		for ( i = 0; i < guys.size; i++ )
		{
			guy = guys[ i ];
			if ( !isalive( guy ) || !can_hunt( guy ) || distance( guy.origin, level.seen_spot ) > 3500 )
				continue;
			if ( isdefined( guy.hunt_next ) && gettime() < guy.hunt_next )
				continue;
			guy.hunt_next = gettime() + randomintrange( 3500, 7000 );
			guy thread hunt_move();
		}
	}
}

can_hunt( guy )
{
	if ( !isalive( guy ) || isdefined( guy.is_proxy ) || isdefined( guy.ridingvehicle ) || isdefined( guy.magic_bullet_shield ) )
		return false;
	if ( isdefined( guy.script_goalvolume ) )
		return false;
	// He stays up in his tower.
	if ( isdefined( guy.script_noteworthy ) && guy.script_noteworthy == "church_lookout" )
		return false;
	if ( isdefined( guy.ent_flag ) && isdefined( guy.ent_flag[ "_stealth_custom_anim" ] ) && guy.ent_flag[ "_stealth_custom_anim" ] )
		return false;
	return true;
}

// One holds and covers, the others close in from the sides; when the snipers are out of sight they comb the way they went.
hunt_move()
{
	self endon( "death" );
	spot = level.seen_spot;
	old = gettime() - level.seen_time;
	if ( old > 4000 )
		spot = spot + vector_multiply( level.seen_way, min( old, 15000 ) / 1000 * 0.6 );
	away = distance( self.origin, spot );
	self.ignoreall = false;
	if ( flag( "_stealth_spotted" ) && away < 1200 && randomint( 100 ) < 30 && isdefined( self.enemy ) && self cansee( self.enemy ) )
	{
		self setgoalpos( self.origin );
		self.goalradius = 80;
		return;
	}
	near = 120;
	far = 500;
	if ( away > 1500 )
	{
		near = 400;
		far = 1000;
	}
	spots = nodes_around( spot, near, far, 250 );
	best = undefined;
	best_score = 1000000;
	others = getaiarray( "axis" );
	for ( i = 0; i < spots.size && i < 12; i++ )
	{
		score = distance( spots[ i ], self.origin ) + randomint( 300 );
		for ( k = 0; k < others.size; k++ )
		{
			if ( others[ k ] != self && isdefined( others[ k ].hunt_spot ) && distance( others[ k ].hunt_spot, spots[ i ] ) < 220 )
				score += 500;
		}
		if ( score >= best_score )
			continue;
		best = spots[ i ];
		best_score = score;
	}
	if ( !isdefined( best ) )
		best = spot;
	self.hunt_spot = best;
	log_line( "hunter to " + best + " " + int( distance( best, level.seen_spot ) ) + " from the last sighting, " + int( old / 1000 ) + " s old" );
	self notify( "stop_going_to_node" );
	self.goalheight = 120;
	self.goalradius = 90;
	self setgoalpos( best );
	if ( old > 4000 )
		self enable_cqbwalk();
	else
		self disable_cqbwalk();
}

// What the soldiers' radio says about the snipers.
radio()
{
	level endon( "enemy_over" );
	alarm = false;
	corpse = false;
	calls = 0;
	dead = 0;
	for ( ;; )
	{
		wait 0.5;
		if ( flag( "_stealth_spotted" ) && !alarm )
		{
			alarm = true;
			say( "scoutsniper_ru1_sawsomething", "scoutsniper_ru4_sniper", "scoutsniper_ru2_imonit" );
			thread battlechatter_soldiers();
		}
		else if ( !flag( "_stealth_spotted" ) && alarm )
		{
			alarm = false;
			wait 4;
			say( "scoutsniper_ru1_suspicious", "scoutsniper_ru1_checkthewoods", "scoutsniper_ru1_onourway" );
		}
		else if ( flag( "_stealth_found_corpse" ) && !corpse )
		{
			corpse = true;
			say( "scoutsniper_ru1_deadbody", "scoutsniper_ru2_deadbody", "scoutsniper_ru1_whathappened" );
		}
		else if ( isdefined( level.guards_shot ) && level.guards_shot > dead )
		{
			dead = level.guards_shot;
			wait randomfloatrange( 4, 8 );
			if ( !alarm && !flag( "_stealth_spotted" ) )
				say( "scoutsniper_ru2_lostcontactdmitri", "scoutsniper_ru2_comein", "scoutsniper_ru2_sendsomeonetocheck" );
		}
		if ( !flag( "_stealth_found_corpse" ) )
			corpse = false;
	}
}

battlechatter_soldiers()
{
	battlechatter_on( "axis" );
}

say( a, b, c )
{
	if ( !isdefined( level.soldier_active ) )
		return;
	lines = [];
	lines[ 0 ] = a;
	lines[ 1 ] = b;
	lines[ 2 ] = c;
	log_line( "radio " + a );
	level.player playlocalsound( lines[ randomint( 3 ) ] );
}

objective()
{
	level endon( "enemy_over" );
	flag_wait( "initial_setup_done" );
	wait 2;
	while ( !isdefined( level.soldier_active ) )
		wait 0.1;
	objective_add( 1, "active", "Find and kill both enemy snipers." );
	objective_current( 1 );
	next = 0;
	for ( ;; )
	{
		wait 0.2;
		if ( !hero_alive() )
			return;
		if ( gettime() - level.seen_time < 3000 )
			objective_position( 1, level.seen_spot );
		else if ( player_sees_hero() )
			objective_position( 1, level.hero.origin );
		else if ( gettime() > next )
		{
			// Between alarms the radio only knows roughly where they are.
			next = gettime() + 10000;
			objective_position( 1, level.hero.origin + ( randomintrange( -350, 350 ), randomintrange( -350, 350 ), 0 ) );
		}
	}
}

player_sees_hero()
{
	if ( !isdefined( level.soldier_active ) || distance( level.player.origin, level.hero.origin ) > 2000 )
		return false;
	if ( vectordot( anglestoforward( level.player getplayerangles() ), vectornormalize( level.hero.origin - level.player.origin ) ) < 0.85 )
		return false;
	return sighttracepassed( level.player geteye(), level.hero geteye(), false, undefined );
}

proxy_origin()
{
	if ( isdefined( level.proxy ) )
		return level.proxy.origin;
	return "none";
}

test_log()
{
	level endon( "enemy_over" );
	if ( getdvarint( "cod4mod_test" ) == 0 )
		return;
	for ( ;; )
	{
		wait 2;
		if ( hero_alive() && isdefined( level.price ) )
			log_line( "t " + ( gettime() / 1000 ) + " price " + level.price.origin + " hero " + level.hero.origin + " " + level.hero._stealth.logic.stance + " dist " + int( distance( level.hero.origin, level.price.origin ) ) + " vis " + level.hero.maxvisibledist + " spotted " + flag( "_stealth_spotted" ) + " alert " + flag( "_stealth_alert" ) + " event " + flag( "_stealth_event" ) + " axis " + getaiarray( "axis" ).size + " me " + level.player.origin + " hp " + level.player.health + " team " + level.player.team + " stance " + level.player getstance() + " vel " + level.player getvelocity() + " proxy " + proxy_origin() + " active " + isdefined( level.soldier_active ) );
	}
}

// Tests only: cod4mod_test 2 aims the player at the hero, and the test holds +attack.
test_bot()
{
	level endon( "enemy_over" );
	last = 0;
	for ( ;; )
	{
		wait 0.05;
		if ( !isdefined( level.soldier_active ) || !hero_alive() )
			continue;
		target = level.hero;
		if ( getdvarint( "cod4mod_test" ) == 3 )
			target = level.price;
		away = distance( level.player.origin, target.origin );
		if ( away > 600 && gettime() > last + 6000 )
		{
			last = gettime();
			level.player setorigin( target.origin + vector_multiply( anglestoforward( ( 0, target.angles[ 1 ] + 180, 0 ) ), 250 ) + ( 0, 0, 20 ) );
		}
		level.player setplayerangles( vectortoangles( target geteye() - ( 0, 0, 10 ) - level.player geteye() ) );
	}
}

// The soldiers' side of the mission's beginning.
intro()
{
	wait 0.05;
	setsaveddvar( "compass", 0 );
	setsaveddvar( "ammoCounterHide", "1" );
	setsaveddvar( "hud_showStance", 0 );
	black = newhudelem();
	black.horzalign = "fullscreen";
	black.vertalign = "fullscreen";
	black.foreground = true;
	black setshader( "black", 640, 480 );
	title = big_text( "Pripyat, Ukraine", -20, 1.8, ( 0.8, 1, 0.8 ) );
	line = big_text( "Zakhaev's men. Two intruders were seen in the exclusion zone.", 10, 1.4, ( 0.8, 1, 0.8 ) );
	wait 5;
	black fadeovertime( 1.5 );
	black.alpha = 0;
	title fadeovertime( 1.5 );
	title.alpha = 0;
	line fadeovertime( 1.5 );
	line.alpha = 0;
	wait 1.5;
	black destroy();
	title destroy();
	line destroy();
	level notify( "introscreen_complete" );
	level.player freezecontrols( false );
	setsaveddvar( "compass", 1 );
	setsaveddvar( "ammoCounterHide", "0" );
	setsaveddvar( "hud_showStance", 1 );
}


// ---------------------------------------------------------------- plays the soldier for a recording (see src/record.cpp)

vb_cmd( text )
{
	logstring( "cmd:" + text );
}

vb_key( name, on )
{
	if ( !isdefined( level.vb_keys[ name ] ) )
		level.vb_keys[ name ] = false;
	if ( level.vb_keys[ name ] == on )
		return;
	level.vb_keys[ name ] = on;
	if ( on )
		vb_cmd( "+" + name );
	else
		vb_cmd( "-" + name );
}

vb_release()
{
	keys = getarraykeys( level.vb_keys );
	for ( i = 0; i < keys.size; i++ )
		vb_key( keys[ i ], false );
}

vb_walk( spot, gate )
{
	p = level.player;
	away = spot - p.origin;
	yaw = vectortoangles( away );
	rel = vb_clamp( yaw[ 1 ] - vb_angle( 1 ) );
	vb_key( "forward", abs( rel ) < 67 );
	vb_key( "back", abs( rel ) > 113 );
	vb_key( "moveleft", rel > 23 && rel < 157 );
	vb_key( "moveright", rel < -23 && rel > -157 );
	if ( gate && abs( rel ) < 30 )
		vb_key( "breath_sprint", true );
	else
		vb_key( "breath_sprint", false );
}

vb_stop()
{
	vb_key( "forward", false );
	vb_key( "back", false );
	vb_key( "moveleft", false );
	vb_key( "moveright", false );
	vb_key( "breath_sprint", false );
}

vb_clamp( a )
{
	while ( a > 180 )
		a -= 360;
	while ( a < -180 )
		a += 360;
	return a;
}

vb_angle( i )
{
	a = level.player getplayerangles();
	return a[ i ];
}

vb_eye()
{
	e = level.player geteye();
	return e[ 2 ];
}

vb_clear( from, to )
{
	end = playerphysicstrace( from + ( 0, 0, 22 ), to + ( 0, 0, 22 ) );
	return distance( end, to + ( 0, 0, 22 ) ) < 12;
}

// The next corner on the way: the node that brings him closest and that he can walk to in a straight line.
vb_next( goal )
{
	p = level.player;
	if ( distance( p.origin, goal ) < 500 && abs( goal[ 2 ] - p.origin[ 2 ] ) < 60 && vb_clear( p.origin, goal ) )
		return goal;
	best = undefined;
	best_score = 10000000;
	for ( i = 0; i < level.vb_nodes.size; i++ )
	{
		o = level.vb_nodes[ i ];
		away = distance( o, p.origin );
		if ( away < 110 || away > 750 || abs( o[ 2 ] - p.origin[ 2 ] ) > away * 0.5 )
			continue;
		score = distance( o, goal ) + randomint( 120 );
		for ( k = 0; k < level.vb_visited.size; k++ )
		{
			if ( distance( level.vb_visited[ k ], o ) < 130 )
				score += 450;
		}
		if ( score >= best_score || !vb_clear( p.origin, o ) )
			continue;
		best = o;
		best_score = score;
	}
	return best;
}

vb_sees( guy )
{
	if ( !isdefined( guy ) || !isalive( guy ) )
		return false;
	p = level.player;
	reach = 1500;
	if ( guy.a.pose == "prone" )
		reach = 330;
	else if ( guy.a.pose == "crouch" )
		reach = 800;
	if ( isdefined( level.vb_target ) && level.vb_target == guy )
		reach = 2000;
	if ( distance( p.origin, guy.origin ) > reach )
		return false;
	if ( vectordot( anglestoforward( p getplayerangles() ), vectornormalize( guy.origin - p.origin ) ) < 0.55 && !( isdefined( level.vb_target ) && level.vb_target == guy ) )
		return false;
	return sighttracepassed( p geteye(), guy geteye(), false, undefined ) || sighttracepassed( p geteye(), guy gettagorigin( "j_spineupper" ), false, undefined );
}

vb_look( spot, dx, dy )
{
	a = vectortoangles( spot - level.player geteye() );
	logstring( "bot t " + ( vb_clamp( a[ 0 ] ) + dy ) + " " + ( vb_clamp( a[ 1 ] ) + dx ) );
}

vb_angles()
{
	for ( ;; )
	{
		a = level.player getplayerangles();
		logstring( "bot a " + vb_clamp( a[ 0 ] ) + " " + vb_clamp( a[ 1 ] ) );
		wait 0.05;
	}
}

video_bot()
{
	level endon( "enemy_over" );
	level.vb_hunt = 0;
	level.vb_keys = [];
	level.vb_visited = [];
	level.vb_nodes = [];
	nodes = getallnodes();
	for ( i = 0; i < nodes.size; i++ )
		level.vb_nodes[ i ] = nodes[ i ].origin;
	thread vb_angles();
	thread vb_over();
	p = level.player;
	seen_since = 0;
	last_seen = -100000;
	last_spot = undefined;
	next = undefined;
	next_until = 0;
	glance = 0;
	glance_until = 0;
	goal = undefined;
	goal_until = 0;
	stuck = 0;
	was = p.origin;
	calm_until = 0;
	for ( ;; )
	{
		wait 0.05;
		if ( !isdefined( level.soldier_active ) || !hero_alive() )
		{
			vb_release();
			level.vb_target = undefined;
			next = undefined;
			level.vb_visited = [];
			calm_until = gettime() + 1500;
			was = p.origin;
			continue;
		}
		if ( gettime() < calm_until )
			continue;
		// Somebody to shoot at?
		target = undefined;
		if ( vb_sees( level.hero ) )
			target = level.hero;
		if ( level.price != level.hero && vb_sees( level.price ) && ( !isdefined( target ) || distance( level.price.origin, p.origin ) < distance( target.origin, p.origin ) - 200 ) )
			target = level.price;
		if ( isdefined( target ) )
		{
			if ( !isdefined( level.vb_target ) || level.vb_target != target )
			{
				seen_since = gettime();
				log_line( "bot sees " + target.name + " at " + int( distance( p.origin, target.origin ) ) );
			}
			level.vb_target = target;
			last_seen = gettime();
			last_spot = target.origin;
			vb_fight( target, seen_since );
			next = undefined;
			continue;
		}
		if ( isdefined( level.vb_target ) && gettime() - last_seen > 1200 )
			level.vb_target = undefined;
		vb_key( "attack", false );
		vb_key( "speed_throw", false );
		if ( p getcurrentweaponclipammo() < 12 && gettime() - last_seen > 1000 && gettime() - last_seen < 1100 )
			vb_cmd( "+reload;-reload" );
		// Lost: go where he was last, else where the alarm or the radio says.
		if ( isdefined( last_spot ) && gettime() - last_seen < 20000 )
			goal = last_spot;
		else if ( gettime() - level.seen_time < 20000 )
			goal = level.seen_spot;
		else if ( gettime() > goal_until || !isdefined( goal ) )
		{
			spread = int( max( 300, 2200 - level.vb_hunt * 350 ) );
			goal = level.hero.origin + ( randomintrange( 0 - spread, spread ), randomintrange( 0 - spread, spread ), 0 );
			goal_until = gettime() + 16000;
			level.vb_hunt++;
		}
		hurry = distance( p.origin, goal ) > 1400 && gettime() - level.seen_time < 20000;
		if ( !isdefined( next ) || distance( ( next[ 0 ], next[ 1 ], 0 ), ( p.origin[ 0 ], p.origin[ 1 ], 0 ) ) < 45 || gettime() > next_until )
		{
			if ( isdefined( next ) )
			{
				level.vb_visited[ level.vb_visited.size ] = next;
				if ( level.vb_visited.size > 14 )
				{
					keep = [];
					for ( i = level.vb_visited.size - 8; i < level.vb_visited.size; i++ )
						keep[ keep.size ] = level.vb_visited[ i ];
					level.vb_visited = keep;
				}
			}
			next = vb_next( goal );
			next_until = gettime() + 7000;
			if ( !isdefined( next ) )
			{
				vb_stop();
				wait 0.5;
				level.vb_visited = [];
				continue;
			}
		}
		if ( gettime() > glance_until )
		{
			glance_until = gettime() + randomintrange( 900, 2600 );
			glance = 0;
			if ( randomint( 100 ) < 60 )
				glance = randomintrange( -42, 42 );
			if ( hurry )
				glance = 0;
		}
		vb_look( ( next[ 0 ], next[ 1 ], vb_eye() - 12 ), glance, 0 );
		vb_walk( next, hurry );
		if ( distance( p.origin, was ) < 2 )
			stuck += 0.05;
		else
			stuck = 0;
		was = p.origin;
		if ( stuck > 0.7 )
		{
			stuck = 0;
			vb_cmd( "+gostand;-gostand" );
			level.vb_visited[ level.vb_visited.size ] = next;
			next = undefined;
		}
	}
}

vb_fight( target, since )
{
	p = level.player;
	away = distance( p.origin, target.origin );
	age = gettime() - since;
	aim = target geteye() - ( 0, 0, 12 );
	sway = 13 / max( away, 120 ) * 57;
	if ( age < 1800 )
		sway = sway * 2.2;
	// What he does between shots: sidesteps, now and then a crouch or a few steps closer.
	if ( !isdefined( level.vb_step_until ) || gettime() > level.vb_step_until )
	{
		level.vb_step_until = gettime() + randomintrange( 450, 1100 );
		level.vb_step = randomint( 6 );
		level.vb_sx = randomfloatrange( -1, 1 ) * sway;
		level.vb_sy = randomfloatrange( -1, 1 ) * sway * 0.6;
	}
	vb_look( aim, level.vb_sx, level.vb_sy );
	a = vectortoangles( aim - p geteye() );
	off = abs( vb_clamp( a[ 1 ] - vb_angle( 1 ) ) ) + abs( vb_clamp( a[ 0 ] - vb_angle( 0 ) ) );
	vb_key( "breath_sprint", false );
	vb_key( "forward", level.vb_step == 2 && away > 500 );
	vb_key( "back", false );
	vb_key( "moveleft", level.vb_step == 0 );
	vb_key( "moveright", level.vb_step == 1 );
	vb_key( "speed_throw", away > 260 && age > 250 );
	// Reaction first, then bursts.
	ready = age > 1000 && off < 2 + 3 * sway;
	burst = ( gettime() % 900 ) < 380;
	if ( away < 350 )
		burst = ( gettime() % 600 ) < 420;
	vb_key( "attack", ready && burst );
}

vb_over()
{
	level waittill( "enemy_over" );
	wait 0.1;
	vb_release();
	logstring( "bot off" );
}

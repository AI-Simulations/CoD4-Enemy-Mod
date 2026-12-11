// MW3 Survival tables (mw3ref so_survival/tier_1..4.csv, survival_waves.csv rows 100+, ranktable.csv), ported as data.
// Wave row ("-" = empty): "wave,bossdelay,squadtype,count,specials,special counts,bosses (AI),bosses (non-AI),repeating"

wave_rows( tier )
{
	w = [];
	switch ( tier )
	{
	case 1:
		w[ 0 ] = "1,1,easy,7,-,-,-,-,-";
		w[ 1 ] = "2,1,easy,9,-,-,-,-,-";
		w[ 2 ] = "3,1,easy,9,dog_reg,2,-,-,-";
		w[ 3 ] = "4,1,regular,7,-,-,-,-,-";
		w[ 4 ] = "5,1,regular,9,-,-,-,-,-";
		w[ 5 ] = "6,1,-,-,-,-,-,chopper chopper,-";
		w[ 6 ] = "7,1,regular,8,martyrdom,4,-,-,-";
		w[ 7 ] = "8,1,regular,10,martyrdom,4,-,-,-";
		w[ 8 ] = "9,1,regular,8,martyrdom dog_reg,4 2,-,-,-";
		w[ 9 ] = "10,1,-,-,-,-,jug_regular,-,-";
		w[ 10 ] = "11,1,hardened,7,-,-,-,-,-";
		w[ 11 ] = "12,1,hardened,9,-,-,-,-,-";
		w[ 12 ] = "13,1,hardened,9,martyrdom,4,-,-,-";
		w[ 13 ] = "14,1,hardened,9,martyrdom dog_reg,4 2,-,-,-";
		w[ 14 ] = "15,1,-,-,-,-,jug_regular jug_regular,-,-";
		w[ 15 ] = "16,1,veteran,7,-,-,-,-,-";
		w[ 16 ] = "17,1,veteran,9,-,-,-,-,-";
		w[ 17 ] = "18,1,veteran,10,martyrdom,4,-,-,-";
		w[ 18 ] = "19,1,veteran,10,martyrdom dog_reg,4 3,-,-,-";
		w[ 19 ] = "20,1,-,-,-,-,jug_regular jug_regular jug_regular,-,-";
		w[ 20 ] = "21,1,elite,8,-,-,-,-,-";
		w[ 21 ] = "22,1,elite,10,claymore,4,-,-,-";
		w[ 22 ] = "23,1,elite,8,martyrdom claymore,3 3,-,chopper,1";
		w[ 23 ] = "24,0,elite,6,martyrdom claymore dog_splode,3 3 3,-,chopper,1";
		w[ 24 ] = "25,0,elite,10,martyrdom claymore dog_splode,3 3 3,-,chopper,1";
		w[ 25 ] = "26,0,elite,6,dog_splode,4,jug_explosive jug_explosive jug_riotshield,-,1";
		break;
	case 2:
		w[ 0 ] = "1,1,easy,8,-,-,-,-,-";
		w[ 1 ] = "2,1,easy,9,-,-,-,-,-";
		w[ 2 ] = "3,1,easy,10,dog_reg,3,-,-,-";
		w[ 3 ] = "4,1,regular,8,-,-,-,-,-";
		w[ 4 ] = "5,1,regular,10,-,-,-,-,-";
		w[ 5 ] = "6,0,regular,3,-,-,-,chopper chopper,-";
		w[ 6 ] = "7,1,regular,8,martyrdom dog_splode,3 2,-,-,-";
		w[ 7 ] = "8,1,regular,9,martyrdom dog_splode,4 2,-,-,-";
		w[ 8 ] = "9,0,regular,3,-,-,jug_regular,-,-";
		w[ 9 ] = "10,1,hardened,7,-,-,-,-,-";
		w[ 10 ] = "11,1,hardened,9,-,-,-,-,-";
		w[ 11 ] = "12,0,hardened,3,-,-,jug_riotshield jug_regular,-,-";
		w[ 12 ] = "13,1,hardened,8,chemical,3,-,-,-";
		w[ 13 ] = "14,1,hardened,9,chemical dog_splode,3 2,-,-,-";
		w[ 14 ] = "15,0,hardened,3,chemical dog_splode,3 2,-,chopper chopper,-";
		w[ 15 ] = "16,1,veteran,7,-,-,-,-,-";
		w[ 16 ] = "17,1,veteran,9,-,-,-,-,-";
		w[ 17 ] = "18,0,veteran,3,dog_splode,3,jug_riotshield jug_riotshield,-,-";
		w[ 18 ] = "19,1,veteran,8,chemical martyrdom,3 3,-,-,-";
		w[ 19 ] = "20,1,veteran,10,chemical martyrdom,3 3,-,-,-";
		w[ 20 ] = "21,0,veteran,3,dog_splode,3,jug_riotshield jug_regular jug_regular,-,-";
		w[ 21 ] = "22,1,elite,9,-,-,-,-,1";
		w[ 22 ] = "23,1,elite,11,-,-,-,-,1";
		w[ 23 ] = "24,0,elite,6,dog_splode,4,-,chopper chopper chopper,1";
		w[ 24 ] = "25,1,elite,10,chemical claymore,3 4,-,-,1";
		w[ 25 ] = "26,1,elite,12,chemical claymore,3 4,-,-,1";
		w[ 26 ] = "27,0,elite,6,claymore dog_splode,4 4,jug_explosive jug_explosive jug_riotshield,-,1";
		break;
	case 3:
		w[ 0 ] = "1,1,regular,7,-,-,-,-,-";
		w[ 1 ] = "2,1,regular,9,-,-,-,-,-";
		w[ 2 ] = "3,1,regular,9,dog_splode,3,-,-,-";
		w[ 3 ] = "4,1,regular,8,martyrdom dog_splode,3 3,-,-,-";
		w[ 4 ] = "5,0,-,-,martyrdom dog_splode,3 3,jug_regular,chopper,-";
		w[ 5 ] = "6,1,hardened,7,-,-,-,-,-";
		w[ 6 ] = "7,1,hardened,9,-,-,-,-,-";
		w[ 7 ] = "8,1,hardened,10,dog_splode,3,-,-,-";
		w[ 8 ] = "9,1,hardened,8,claymore dog_splode,3 3,-,-,-";
		w[ 9 ] = "10,0,-,-,claymore dog_splode,3 3,jug_riotshield jug_regular,chopper,-";
		w[ 10 ] = "11,1,veteran,7,-,-,-,-,-";
		w[ 11 ] = "12,1,veteran,9,-,-,-,-,-";
		w[ 12 ] = "13,1,veteran,10,dog_splode,3,-,-,-";
		w[ 13 ] = "14,1,veteran,8,claymore martyrdom dog_splode,3 3 3,-,-,-";
		w[ 14 ] = "15,0,-,-,claymore martyrdom dog_splode,3 3 3,jug_riotshield jug_regular jug_regular,chopper,-";
		w[ 15 ] = "16,1,elite,9,-,-,-,-,-";
		w[ 16 ] = "17,1,elite,12,-,-,-,-,-";
		w[ 17 ] = "18,1,elite,12,chemical,3,-,-,1";
		w[ 18 ] = "19,0,elite,6,chemical dog_splode,3 4,-,chopper chopper chopper,1";
		w[ 19 ] = "20,1,elite,10,claymore chemical martyrdom,3 3 4,-,-,1";
		w[ 20 ] = "21,0,elite,6,chemical dog_splode,3 4,jug_riotshield jug_explosive jug_explosive,-,1";
		break;
	case 4:
		w[ 0 ] = "1,1,regular,8,-,-,-,-,-";
		w[ 1 ] = "2,1,regular,8,-,-,-,-,-";
		w[ 2 ] = "3,1,regular,10,dog_splode,3,-,-,-";
		w[ 3 ] = "4,1,hardened,6,martyrdom,3,-,-,-";
		w[ 4 ] = "5,1,hardened,8,martyrdom,3,-,-,-";
		w[ 5 ] = "6,0,hardened,3,dog_splode,2,jug_regular,chopper,-";
		w[ 6 ] = "7,1,veteran,7,-,-,-,-,-";
		w[ 7 ] = "8,1,veteran,9,-,-,-,-,-";
		w[ 8 ] = "9,1,veteran,6,chemical martyrdom,3 3,-,-,-";
		w[ 9 ] = "10,1,veteran,8,chemical martyrdom,3 3,-,-,-";
		w[ 10 ] = "11,0,veteran,3,dog_splode,2,jug_riotshield jug_regular,chopper,-";
		w[ 11 ] = "12,1,elite,8,-,-,-,-,-";
		w[ 12 ] = "13,1,elite,10,-,-,-,-,-";
		w[ 13 ] = "14,1,elite,8,chemical martyrdom,3 3,-,-,-";
		w[ 14 ] = "15,1,elite,10,chemical martyrdom,3 3,-,-,-";
		w[ 15 ] = "16,0,elite,3,dog_splode,3,jug_explosive jug_riotshield,chopper,-";
		w[ 16 ] = "17,1,elite,7,claymore chemical martyrdom,3 3 3,-,-,1";
		w[ 17 ] = "18,1,elite,8,claymore chemical martyrdom,3 3 3,-,-,1";
		w[ 18 ] = "19,0,elite,6,dog_splode,4,jug_regular jug_regular jug_regular,chopper chopper,1";
		w[ 19 ] = "20,1,elite,9,claymore chemical martyrdom,3 3 3,-,-,1";
		w[ 20 ] = "21,1,elite,10,claymore chemical martyrdom,3 3 3,-,-,1";
		w[ 21 ] = "22,0,elite,6,dog_splode,4,jug_explosive jug_explosive jug_explosive,chopper chopper,1";
		break;
	}
	return w;
}

// MW3 AI types: health, move speed, XP (and money), accuracy; CoD4 stand-ins noted in _cod4mod_survival_ai.gsc
ai_types()
{
	t = [];
	t[ "easy" ] = ai_type( 50, 0.9, 100, 1.3 );
	t[ "regular" ] = ai_type( 86, 1, 125, 1.1 );
	t[ "hardened" ] = ai_type( 158, 1.1, 150, 1.2 );
	t[ "veteran" ] = ai_type( 194, 1.2, 200, 1.5 );
	t[ "elite" ] = ai_type( 266, 1.3, 275, 1.8 );
	t[ "martyrdom" ] = ai_type( 86, 1.1, 150, 1.25 );
	t[ "claymore" ] = ai_type( 158, 1, 150, 1.3 );
	t[ "chemical" ] = ai_type( 135, 1, 150, 1.3 );
	t[ "jug_regular" ] = ai_type( 1000, 1, 500, 1.3 );
	t[ "jug_riotshield" ] = ai_type( 1000, 1.2, 750, 1.3 );
	t[ "jug_explosive" ] = ai_type( 1000, 1.2, 1000, 1.3 );
	t[ "chopper" ] = ai_type( 600, 1, 600, 1.3 );
	t[ "dog_reg" ] = ai_type( 100, 1, 100, 1 );
	t[ "dog_splode" ] = ai_type( 100, 1, 150, 1 );
	t[ "friendly" ] = ai_type( 500, 1, 0, 1.3 );
	return t;
}

ai_type( health, speed, xp, accuracy )
{
	s = spawnstruct();
	s.health = health;
	s.speed = speed;
	s.xp = xp;
	s.accuracy = accuracy;
	return s;
}

// The 50 MW3 ranks: XP needed for each
rank_xp()
{
	r = [];
	r[ 0 ] = 0;
	r[ 1 ] = 7200;
	r[ 2 ] = 14700;
	r[ 3 ] = 22500;
	r[ 4 ] = 30600;
	r[ 5 ] = 39000;
	r[ 6 ] = 47800;
	r[ 7 ] = 57000;
	r[ 8 ] = 66600;
	r[ 9 ] = 76600;
	r[ 10 ] = 87100;
	r[ 11 ] = 98100;
	r[ 12 ] = 110400;
	r[ 13 ] = 124000;
	r[ 14 ] = 138900;
	r[ 15 ] = 155100;
	r[ 16 ] = 172700;
	r[ 17 ] = 191700;
	r[ 18 ] = 212200;
	r[ 19 ] = 234200;
	r[ 20 ] = 257700;
	r[ 21 ] = 283200;
	r[ 22 ] = 310700;
	r[ 23 ] = 340300;
	r[ 24 ] = 371900;
	r[ 25 ] = 405500;
	r[ 26 ] = 441100;
	r[ 27 ] = 479200;
	r[ 28 ] = 519800;
	r[ 29 ] = 562900;
	r[ 30 ] = 608500;
	r[ 31 ] = 656600;
	r[ 32 ] = 707200;
	r[ 33 ] = 760800;
	r[ 34 ] = 817400;
	r[ 35 ] = 877000;
	r[ 36 ] = 939600;
	r[ 37 ] = 1005200;
	r[ 38 ] = 1074300;
	r[ 39 ] = 1146900;
	r[ 40 ] = 1223000;
	r[ 41 ] = 1302600;
	r[ 42 ] = 1385700;
	r[ 43 ] = 1472300;
	r[ 44 ] = 1562400;
	r[ 45 ] = 1656000;
	r[ 46 ] = 1753100;
	r[ 47 ] = 1853700;
	r[ 48 ] = 1957800;
	r[ 49 ] = 2065400;
	return r;
}

rank_name( rank )
{
	names = strtok( "Pfc.,Cpl.,Sgt.,SSgt.,SFC,MSgt.,1stSgt.,SgtMaj.,CSM,2ndLt.,1stLt.,Capt.,Maj.,LtCol.,Col.,BGen.,MajGen.,LtGen.,Gen.", "," );
	first = strtok( "0 3 6 9 12 15 18 21 24 27 30 33 36 39 43 46 47 48 49", " " );
	group = 0;
	for ( i = 0; i < first.size; i++ )
		if ( rank >= int( first[ i ] ) )
			group = i;
	step = rank - int( first[ group ] );
	last = 50;
	if ( group + 1 < first.size )
		last = int( first[ group + 1 ] );
	if ( last - int( first[ group ] ) <= 1 )
		return names[ group ];
	roman = strtok( "I II III IV", " " );
	return names[ group ] + " " + roman[ step ];
}

// CoD4 multiplayer rank insignia for each rank group (rank_name's groups), from survival\zone\mod.ff
rank_icon( rank )
{
	icons = strtok( "rank_pfc1 rank_cpl1 rank_sgt1 rank_ssgt1 rank_gysgt1 rank_msgt1 rank_mgysgt1 rank_mgysgt1 rank_mgysgt1 rank_2ndlt1 rank_1stlt1 rank_capt1 rank_maj1 rank_ltcol1 rank_col1 rank_bgen1 rank_majgen1 rank_ltgen1 rank_gen1", " " );
	first = strtok( "0 3 6 9 12 15 18 21 24 27 30 33 36 39 43 46 47 48 49", " " );
	group = 0;
	for ( i = 0; i < first.size; i++ )
		if ( rank >= int( first[ i ] ) )
			group = i;
	return icons[ group ];
}

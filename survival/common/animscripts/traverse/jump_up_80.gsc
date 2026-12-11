#include animscripts\utility;
#include animscripts\traverse\shared;
#using_animtree( "dog" );
main()
{
	// Survival: soldiers spawn where only the mission's dogs went; the 80-unit jump has no human animation,
	// so a soldier climbs it in one step instead of stopping the game on the dog animation
	if ( self.type != "dog" )
	{
		self endon( "killanimscript" );
		self traverseMode( "nogravity" );
		self traverseMode( "noclip" );
		endnode = self getnegotiationendnode();
		wait 0.2;
		self teleport( endnode.origin );
		self traverseMode( "gravity" );
		self.traverseComplete = true;
		return;
	}
	self endon( "killanimscript" );
	self traverseMode( "nogravity" );
	self traverseMode( "noclip" );

	// orient to the Negotiation start node
	startnode = self getnegotiationstartnode();
	assert( isdefined( startnode ) );
	self OrientMode( "face angle", startnode.angles[ 1 ] );
	
	realHeight = startnode.traverse_height - startnode.origin[ 2 ];
	self thread teleportThread( realHeight - 80 );
		
	self clearanim( %root, 0.2 );
	self setflaggedanimrestart( "jump_up_80", anim.dogTraverseAnims[ "jump_up_80" ], 1, 0.2, 1 );
	
	self animscripts\shared::DoNoteTracks( "jump_up_80" );
	
	self.traverseComplete = true;
}

// RAPEGUN (former internal name) now Tau Cannon - standalone AngelScript port of weapon_custom_rapegun
// Do not load it together with a weapon_custom entity that uses the same classname.
namespace propanictaucannon
{

const string WEAPON_NAME	= "weapon_propanic_taucannon";	// original classname, so placed weapons still work
const int SLOT				= 5;	// 0-based, HUD slot 6
const int POSITION			= 11;	// 10 is used by the boomstick
const int WEIGHT			= 5;
const int MAX_CLIP			= 50;
const int DEFAULT_GIVE		= 600;
const int MAX_CARRY			= 600;
const int PRIMARY_COST		= 5;
const int SECONDARY_COST	= 50;

const string MODEL_V		= "models/trempler/wpn/v_taucannon.mdl";
const string MODEL_P		= "models/trempler/wpn/p_taucannon.mdl";
const string MODEL_W		= "models/trempler/wpn/w_taucannon.mdl";
const string MODEL_ERROR	= "models/error.mdl";	// invisible hitbox of both projectiles

const string SPR_BOLT		= "sprites/trempler/wpn/acid_drip.spr";
const string SPR_BOLT_TRAIL	= "sprites/trempler/wpn/egonbeamx.spr";
const string SPR_ORB		= "sprites/trempler/wpn/greenprojectile.spr";
const string SPR_GREENTRAIL	= "sprites/trempler/wpn/greentrail.spr";		// orb trail and blast rings
const string SPR_SHOCKWAVE	= "sprites/trempler/wpn/shockwave.spr";
const string SPR_ANIM		= "sprites/trempler/wpn/anim_spr4.spr";
const string SPR_PUFF		= "sprites/trempler/wpn/acid_puff2.spr";
const string SPR_SPIT		= "sprites/pitdronespit.spr";
const string SPR_EXPGREEN	= "sprites/trempler/wpn/exp_green.spr";
const string SPR_GLOWA		= "sprites/trempler/wpn/greenglowa.spr";

const string SND_DEPLOY		= "trempler/wpn/bfg_spin.wav";		// also the reload sound
const string SND_EMPTY1		= "trempler/wpn/laser_node_power_off.wav";
const string SND_EMPTY2		= "buttons/blip3.wav";
const string SND_BOLT		= "trempler/wpn/beamrifle_fire1.wav";
const string SND_ORB		= "trempler/wpn/bfg_fire.wav";
const string SND_ORB_FLY	= "trempler/wpn/smartgun_lgtngball_fly.wav";
const string SND_BOLT_HIT	= "debris/beamstart5.wav";
const string SND_BLAST1		= "trempler/wpn/beamrifle_fire2.wav";
const string SND_BLAST2		= "trempler/wpn/bfg_fire_sunofgod.wav";

enum anim_e
{
	ANIM_IDLE = 0,	// idle anims are 0 and 1
	ANIM_SHOOT = 2,
	ANIM_RELOAD = 4,
	ANIM_DEPLOY = 5
};

class weapon_propanic_taucannon : ScriptBasePlayerWeaponEntity
{
	protected CBasePlayer@ m_pPlayer
	{
		get const { return cast<CBasePlayer@>(self.m_hPlayer.GetEntity()); }
		set { self.m_hPlayer = EHandle(@value); }
	}

	void Spawn()
	{
		Precache();
		g_EntityFuncs.SetModel( self, self.GetW_Model(MODEL_W) );
		self.m_iDefaultAmmo = MAX_CLIP;
		self.m_bExclusiveHold = true;
		self.FallInit();
	}

	void Precache()
	{
		self.PrecacheCustomModels();

		array<string> models = { MODEL_V, MODEL_P, MODEL_W, MODEL_ERROR, SPR_BOLT, SPR_BOLT_TRAIL, SPR_ORB,
			SPR_GREENTRAIL, SPR_SHOCKWAVE, SPR_ANIM, SPR_PUFF, SPR_SPIT, SPR_EXPGREEN, SPR_GLOWA, SPR_GLOWA };
		for( uint i = 0; i < models.length(); i++ )
			g_Game.PrecacheModel( models[i] );

		array<string> sounds = { SND_DEPLOY, SND_EMPTY1, SND_EMPTY2, SND_BOLT, SND_ORB, SND_ORB_FLY,
			SND_BOLT_HIT, SND_BLAST1, SND_BLAST2 };
		for( uint i = 0; i < sounds.length(); i++ )
		{
			g_SoundSystem.PrecacheSound( sounds[i] );
			g_Game.PrecacheGeneric( "sound/" + sounds[i] );
		}
	}

	bool GetItemInfo( ItemInfo& out info )
	{
		info.iMaxAmmo1	= MAX_CARRY;
		info.iMaxAmmo2	= -1;
		info.iMaxClip	= MAX_CLIP;
		info.iSlot		= SLOT;
		info.iPosition	= POSITION;
		
		//info.iFlags		= ITEM_FLAG_SELECTONEMPTY | ITEM_FLAG_NOAUTOSWITCHEMPTY | ITEM_FLAG_LIMITINWORLD;  //use this line instead if you want the weapon to be unique like minigun/shockroach
		info.iFlags 	= ITEM_FLAG_SELECTONEMPTY | ITEM_FLAG_NOAUTORELOAD;
		
		info.iWeight	= WEIGHT;
		return true;
	}

	bool AddToPlayer( CBasePlayer@ pPlayer )
	{
		if( !BaseClass.AddToPlayer(pPlayer) )
			return false;

		@m_pPlayer = pPlayer;

		NetworkMessage msg( MSG_ONE, NetworkMessages::WeapPickup, pPlayer.edict() );
			msg.WriteLong( self.m_iId );
		msg.End();
		return true;
	}

	bool Deploy()
	{
		bool bResult = self.DefaultDeploy( self.GetV_Model(MODEL_V), self.GetP_Model(MODEL_P), ANIM_DEPLOY, "egon" );
		if( bResult )
			g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_VOICE, SND_DEPLOY, 1.0, ATTN_NORM );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.5;
		self.m_flTimeWeaponIdle = g_Engine.time + 1.0;
		return bResult;
	}

	// Fast green bolt
	void PrimaryAttack()
	{
		if( CanFire(PRIMARY_COST, SND_EMPTY1) )
			Fire( false );
	}

	// Slow orb with the big chain explosion
	void SecondaryAttack()
	{
		if( CanFire(SECONDARY_COST, SND_EMPTY2) )
			Fire( true );
	}

	private bool CanFire( int iCost, const string& in szEmptySound )
	{
		bool bUnderwater = m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD;

		if( !bUnderwater && self.m_iClip >= iCost )
			return true;

		// Like the original: the secondary reloads if there is enough reserve
		if( !bUnderwater && iCost == SECONDARY_COST && m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) >= iCost )
		{
			self.m_flNextSecondaryAttack = g_Engine.time + 1.0;
			Reload();
			return false;
		}

		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, szEmptySound, 1.0, ATTN_NORM );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.8;
		return false;
	}

	private void Fire( bool bOrb )
	{
		self.m_iClip -= bOrb ? SECONDARY_COST : PRIMARY_COST;

		m_pPlayer.m_iWeaponVolume = NORMAL_GUN_VOLUME;
		m_pPlayer.m_iWeaponFlash = BRIGHT_GUN_FLASH;
		m_pPlayer.SetAnimation( PLAYER_ATTACK1 );
		self.SendWeaponAnim( ANIM_SHOOT );
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, bOrb ? SND_ORB : SND_BOLT, 1.0, ATTN_NORM );

		Math.MakeVectors( m_pPlayer.pev.v_angle );
		Vector vecStart = m_pPlayer.GetGunPosition() + g_Engine.v_right * 6 + g_Engine.v_forward * 16;
		Vector vecDir = g_Engine.v_forward;

		// The bolt has 3 degrees of spread
		if( !bOrb )
		{
			float flRadius = tan( 3.0 * Math.PI / 180.0 ) * sqrt( Math.RandomFloat(0, 1) );
			float flAngle = Math.RandomFloat( 0, 2 * Math.PI );
			vecDir = (vecDir + g_Engine.v_right * (cos(flAngle) * flRadius) + g_Engine.v_up * (sin(flAngle) * flRadius)).Normalize();
		}

		// The original "kickback" pushes to the right
		m_pPlayer.pev.velocity = m_pPlayer.pev.velocity + g_Engine.v_right * (bOrb ? 100 : 20);

		CBaseEntity@ pShot = g_EntityFuncs.Create( "propanictaucannon_projectile", vecStart, g_vecZero, true, m_pPlayer.edict() );
		pShot.pev.iuser1 = bOrb ? 1 : 0;
		pShot.pev.velocity = vecDir * (bOrb ? 500 : 2200);
		g_EntityFuncs.DispatchSpawn( pShot.edict() );

		Vector vecLight = m_pPlayer.pev.origin + g_Engine.v_forward * 50;
		if( bOrb )
			DynamicLight( vecLight, 2, 39, 255, 28, 5, 10 );
		else
			DynamicLight( vecLight, 1, 47, 255, 33, 5, 10 );

		m_pPlayer.pev.punchangle.x = -Math.RandomFloat( -2, 2 );

		if( self.m_iClip <= 0 && m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			m_pPlayer.SetSuitUpdate( "!HEV_AMO0", false, 0 );

		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + (bOrb ? 4.0 : 0.8);
		self.m_flTimeWeaponIdle = g_Engine.time + Math.RandomFloat( 10, 15 );
	}

	void Reload()
	{
		if( self.m_iClip >= MAX_CLIP || m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			return;

		if( self.DefaultReload( MAX_CLIP, ANIM_RELOAD, 4.5, 0 ) )
		{
			g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_VOICE, SND_DEPLOY, 1.0, ATTN_NORM );
			self.m_flTimeWeaponIdle = g_Engine.time + 5;
			BaseClass.Reload();
		}
	}

	void WeaponIdle()
	{
		self.ResetEmptySound();

		if( self.m_flTimeWeaponIdle > g_Engine.time )
			return;

		self.SendWeaponAnim( ANIM_IDLE + Math.RandomLong(0, 1) );
		self.m_flTimeWeaponIdle = g_Engine.time + 5;
	}
}

// pev.iuser1: 0 = bolt, 1 = orb
class propanictaucannon_projectile : ScriptBaseEntity
{
	private EHandle m_hSprite;

	private bool IsOrb() { return pev.iuser1 == 1; }

	void Spawn()
	{
		bool bOrb = IsOrb();

		pev.movetype = MOVETYPE_FLY;
		pev.solid = SOLID_BBOX;
		g_EntityFuncs.SetModel( self, MODEL_ERROR );
		g_EntityFuncs.SetSize( self.pev, Vector(-6, -6, -6), Vector(6, 6, 6) );
		g_EntityFuncs.SetOrigin( self, pev.origin );

		pev.rendermode = kRenderTransColor;
		pev.renderamt = 0;

		dictionary keys;
		keys["origin"] = pev.origin.ToString();
		keys["model"] = bOrb ? SPR_ORB : SPR_BOLT;
		keys["rendermode"] = "5";
		keys["renderamt"] = "200";
		keys["rendercolor"] = "255 255 255";
		keys["scale"] = "1";

		CBaseEntity@ pSprite = g_EntityFuncs.CreateEntity( "env_sprite", keys, true );
		pSprite.pev.movetype = MOVETYPE_FOLLOW;
		@pSprite.pev.aiment = self.edict();
		m_hSprite = pSprite;

		NetworkMessage trail( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			trail.WriteByte( TE_BEAMFOLLOW );
			trail.WriteShort( self.entindex() );
			trail.WriteShort( g_EngineFuncs.ModelIndex(bOrb ? SPR_GREENTRAIL : SPR_BOLT_TRAIL) );
			trail.WriteByte( bOrb ? 6 : 3 );	// life
			trail.WriteByte( bOrb ? 40 : 6 );	// width
			trail.WriteByte( bOrb ? 255 : 31 );
			trail.WriteByte( bOrb ? 255 : 241 );
			trail.WriteByte( bOrb ? 255 : 19 );
			trail.WriteByte( bOrb ? 255 : 180 );
		trail.End();

		if( bOrb )
			g_SoundSystem.EmitSound( self.edict(), CHAN_BODY, SND_ORB_FLY, 1.0, ATTN_NORM );

		pev.nextthink = g_Engine.time + 10.0;
	}

	void UpdateOnRemove()
	{
		if( IsOrb() )
			g_SoundSystem.StopSound( self.edict(), CHAN_BODY, SND_ORB_FLY );

		if( m_hSprite.IsValid() )
			g_EntityFuncs.Remove( m_hSprite.GetEntity() );

		BaseClass.UpdateOnRemove();
	}

	// Lifetime ran out: explode where it is
	void Think()
	{
		Explode();
	}

	void Touch( CBaseEntity@ pOther )
	{
		if( pev.iuser2 == 1 )	// already spent
			return;

		Vector vecDir = pev.velocity.Normalize();
		CBaseEntity@ pOwner = g_EntityFuncs.Instance( pev.owner );

		if( pOwner !is null && pOther.entindex() != 0 && pOther.pev.takedamage != DAMAGE_NO )
		{
			TraceResult tr;
			g_Utility.TraceLine( pev.origin - vecDir * 8, pev.origin + vecDir * 64, dont_ignore_monsters, self.edict(), tr );

			Vector vecOldVelocity = pOther.pev.velocity;
			int iType = DMG_SONIC | DMG_ENERGYBEAM;
			if( IsOrb() )
				iType |= DMG_ALWAYSGIB;

			g_WeaponFuncs.ClearMultiDamage();
			pOther.TraceAttack( pOwner.pev, IsOrb() ? 123 : 70, vecDir, tr, iType );
			g_WeaponFuncs.ApplyMultiDamage( pOwner.pev, pOwner.pev );

			pOther.pev.velocity = vecOldVelocity;
		}

		if( pOther.IsMonster() && !pOther.IsMachine() )
			pOther.pev.velocity = pOther.pev.velocity + vecDir * (IsOrb() ? 100 : 20);

		Explode();
	}

	private void Explode()
	{
		pev.iuser2 = 1;

		Vector pos = pev.origin;
		Vector vecDir = pev.velocity.Length() > 0 ? pev.velocity.Normalize() : Vector(0, 0, -1);

		TraceResult tr;
		g_Utility.TraceLine( pos - vecDir * 8, pos + vecDir * 32, ignore_monsters, self.edict(), tr );
		bool bHit = tr.flFraction < 1.0 && tr.pHit !is null;
		Vector normal = bHit ? tr.vecPlaneNormal : Vector(0, 0, 1);
		Vector offset = bHit ? tr.vecPlaneNormal : g_vecZero;

		EHandle hOwner = g_EntityFuncs.Instance( pev.owner );

		if( IsOrb() )
		{
			if( bHit )
				Decal( tr, "{crack" + Math.RandomLong(3, 4) );
			OrbBlast( 0, pos, offset, normal, hOwner );
		}
		else
		{
			if( bHit )
				Decal( tr, "{mommablob" );
			BoltBlast( pos, normal, hOwner );
		}

		g_EntityFuncs.Remove( self );
	}

	private void Decal( const TraceResult& in tr, const string& in szDecal )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_GUNSHOTDECAL );
			m.WriteCoord( tr.vecEndPos.x );
			m.WriteCoord( tr.vecEndPos.y );
			m.WriteCoord( tr.vecEndPos.z );
			m.WriteShort( g_EngineFuncs.IndexOfEdict(tr.pHit) );
			m.WriteByte( g_EngineFuncs.DecalIndex(szDecal) );
		m.End();
	}
}

// Effect "taucannonfx3": the bolt impact
void BoltBlast( const Vector& in pos, const Vector& in normal, EHandle hOwner )
{
	Explosion( pos, SPR_EXPGREEN, 15, 30, 2 | 4 );
	Damage( pos, hOwner, 50, 80, DMG_BLAST | DMG_ALWAYSGIB );
	DynamicLight( pos, 18, 25, 255, 19, 4, 15 );
	DynamicLight( pos, 12, 20, 255, 208, 8, 30 );
	PointEffect( TE_SPARKS, pos );
	GlowSprite( pos, SPR_GLOWA, 1, 3 );
	Spray( pos, normal, 8, 64, 255 );
	Implosion( pos, 64, 16, 0 );
	Particles( pos, normal, SPR_PUFF, 15, 3, 30 );
	Streaks( pos, normal, 2, 30, 600, 500 );
	PlayAt( pos, SND_BOLT_HIT );
}

// The orb chain: taucannonfx, taucannonfx2, nuke, nuke1, nuke2, nuke3
void OrbBlast( int stage, Vector pos, Vector offset, Vector normal, EHandle hOwner )
{
	if( stage == 0 )
	{
		Explosion( pos + offset * 30, SPR_ANIM, 30, 30, 2 | 4 | 8 );
		Damage( pos + offset * 30, hOwner, 150, 512, DMG_BLAST | DMG_ALWAYSGIB );
		DynamicLight( pos, 40, 38, 255, 70, 8, 15 );
		DynamicLight( pos, 35, 26, 175, 153, 9, 20 );
		PointEffect( TE_SPARKS, pos );
		GlowSprite( pos, SPR_GLOWA, 4, 15 );
		Implosion( pos, 64, 100, 0 );
		Particles( pos, normal, SPR_ANIM, 25, 7, 30 );
		Streaks( pos, normal, 2, 20, 666, 256 );
		g_PlayerFuncs.ScreenShake( pos, 5, 150, 0.75, 128 );
		PlayAt( pos, SND_BLAST1 );

		g_Scheduler.SetTimeout( "OrbBlast", 0.5, 1, pos, offset, normal, hOwner );
	}
	else if( stage == 1 )
	{
		Explosion( pos + offset * 30, SPR_ANIM, 80, 30, 2 | 4 | 8 );
		Damage( pos + offset * 30, hOwner, 250, 512, DMG_BLAST | DMG_ALWAYSGIB );
		DynamicLight( pos, 70, 86, 255, 60, 120, 20 );
		DynamicLight( pos, 40, 168, 255, 7, 64, 40 );
		PointEffect( TE_SPARKS, pos );
		GlowSprite( pos, SPR_GLOWA, 16, 35 );
		Spray( pos, normal, 10, 100, 120 );
		Particles( pos, normal, SPR_PUFF, 40, 10, 40 );
		Streaks( pos, normal, 2, 50, 500, 600 );
		PlayAt( pos, SND_BLAST2 );

		OrbBlast( 2, pos, offset, normal, hOwner );
	}
	else
	{
		// Stages 2 to 5 are the expanding rings
		int iShape = TE_BEAMTORUS;
		string szSprite = SPR_GREENTRAIL;
		int iWidth = 32;

		if( stage == 3 )
		{
			iShape = TE_BEAMDISK;
			szSprite = SPR_SHOCKWAVE;
		}
		else if( stage == 4 )
			iWidth = 100;
		else if( stage == 5 )
		{
			iShape = TE_BEAMCYLINDER;
			iWidth = 255;
		}

		Ring( iShape, pos + offset * 8, szSprite, iWidth );
		Damage( pos + offset * 8, hOwner, 100, 100, DMG_BLAST | DMG_ALWAYSGIB );
		PointEffect( TE_SPARKS, pos );

		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_ARMOR_RICOCHET );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteByte( 0 );
		m.End();

		if( stage == 2 )
			OrbBlast( 3, pos, offset, normal, hOwner );
		else if( stage < 5 )
			g_Scheduler.SetTimeout( "OrbBlast", 0.1, stage + 1, pos, offset, normal, hOwner );
	}
}

void Damage( const Vector& in pos, EHandle hOwner, float flDamage, float flRadius, int iType )
{
	if( !hOwner.IsValid() )
		return;

	CBaseEntity@ pOwner = hOwner.GetEntity();
	g_WeaponFuncs.RadiusDamage( pos, pOwner.pev, pOwner.pev, flDamage, flRadius, CLASS_NONE, iType );
}

void Explosion( const Vector& in pos, const string& in sprite, int scale, int fps, int flags )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_EXPLOSION );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteShort( g_EngineFuncs.ModelIndex(sprite) );
		m.WriteByte( scale );
		m.WriteByte( fps );
		m.WriteByte( flags );
	m.End();
}

void Ring( int iShape, const Vector& in pos, const string& in sprite, int width )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( iShape );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z + 512 );	// radius
		m.WriteShort( g_EngineFuncs.ModelIndex(sprite) );
		m.WriteByte( 10 );		// start frame
		m.WriteByte( 0 );		// framerate
		m.WriteByte( 8 );		// life
		m.WriteByte( width );
		m.WriteByte( 1 );		// noise
		m.WriteByte( 255 );
		m.WriteByte( 255 );
		m.WriteByte( 255 );
		m.WriteByte( 255 );
		m.WriteByte( 8 );		// scroll
	m.End();
}

void PointEffect( int iType, const Vector& in pos )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( iType );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
	m.End();
}

void GlowSprite( const Vector& in pos, const string& in sprite, int life, int scale )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_GLOWSPRITE );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteShort( g_EngineFuncs.ModelIndex(sprite) );
		m.WriteByte( life );
		m.WriteByte( scale );
		m.WriteByte( 255 );
	m.End();
}

void Spray( const Vector& in pos, const Vector& in dir, int count, int speed, int noise )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_SPRITE_SPRAY );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteCoord( dir.x );
		m.WriteCoord( dir.y );
		m.WriteCoord( dir.z );
		m.WriteShort( g_EngineFuncs.ModelIndex(SPR_SPIT) );
		m.WriteByte( count );
		m.WriteByte( speed );
		m.WriteByte( noise );
	m.End();
}

void Implosion( const Vector& in pos, int radius, int count, int life )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_IMPLOSION );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteByte( radius );
		m.WriteByte( count );
		m.WriteByte( life );
	m.End();
}

void Particles( const Vector& in pos, const Vector& in normal, const string& in sprite, int count, int scale, int speed )
{
	Vector end = pos + normal;

	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_SPRITETRAIL );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteCoord( end.x );
		m.WriteCoord( end.y );
		m.WriteCoord( end.z );
		m.WriteShort( g_EngineFuncs.ModelIndex(sprite) );
		m.WriteByte( count );
		m.WriteByte( 0 );			// life
		m.WriteByte( scale );
		m.WriteByte( speed / 2 );	// random speed
		m.WriteByte( speed );
	m.End();
}

void Streaks( const Vector& in pos, const Vector& in normal, int color, int count, int speed, int noise )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_STREAK_SPLASH );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteCoord( normal.x );
		m.WriteCoord( normal.y );
		m.WriteCoord( normal.z );
		m.WriteByte( color );
		m.WriteShort( count );
		m.WriteShort( speed );
		m.WriteShort( noise );
	m.End();
}

void DynamicLight( const Vector& in pos, int radius, int r, int g, int b, int life, int decay )
{
	NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
		m.WriteByte( TE_DLIGHT );
		m.WriteCoord( pos.x );
		m.WriteCoord( pos.y );
		m.WriteCoord( pos.z );
		m.WriteByte( radius );
		m.WriteByte( r );
		m.WriteByte( g );
		m.WriteByte( b );
		m.WriteByte( life );
		m.WriteByte( decay );
	m.End();
}

void PlayAt( const Vector& in pos, const string& in sound )
{
	g_SoundSystem.PlaySound( g_EntityFuncs.IndexEnt(0), CHAN_STATIC, sound, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );
}

void Register()
{
	g_CustomEntityFuncs.RegisterCustomEntity( "propanictaucannon::propanictaucannon_projectile", "propanictaucannon_projectile" );
	g_CustomEntityFuncs.RegisterCustomEntity( "propanictaucannon::weapon_propanic_taucannon", WEAPON_NAME );
	g_ItemRegistry.RegisterWeapon( WEAPON_NAME, "trempler/wpn", "556", "", "ammo_556" );
}

} // namespace taucannon

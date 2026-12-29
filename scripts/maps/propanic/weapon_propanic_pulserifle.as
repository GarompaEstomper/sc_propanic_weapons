// BOOMSTICK (former internal name) now Pulse Rifle - standalone AngelScript port of weapon_custom_boomstick
// Do not load it together with a weapon_custom entity that uses the same classname.
namespace propanicpulserifle
{

const string WEAPON_NAME	= "weapon_propanic_pulserifle";
const int SLOT				= 5;	// 0-based, HUD slot 6
const int POSITION			= 12;	// original used -1 (automatic)
const int WEIGHT			= 5;
const int MAX_CLIP			= 20;
const int DEFAULT_GIVE		= 600;
const int MAX_CARRY			= 600;
const int SECONDARY_COST	= 10;

const string MODEL_V		= "models/trempler/wpn/v_pulserifle.mdl";
const string MODEL_P		= "models/trempler/wpn/p_pulserifle.mdl";
const string MODEL_W		= "models/trempler/wpn/w_pulserifle.mdl";
const string MODEL_ERROR	= "models/error.mdl";	// invisible hitbox of both projectiles

const string SPR_SHOT		= "sprites/trempler/wpn/laserflarex.spr";
const string SPR_TRAIL		= "sprites/lgtning.spr";
const string SPR_GLOW		= "sprites/trempler/wpn/lens_flare4.spr";
const string SPR_PART		= "sprites/trempler/wpn/proj1.spr";
const string SPR_SMALL		= "sprites/trempler/wpn/exp_red.spr";
const string SPR_BIG		= "sprites/trempler/wpn/uexplo.spr";

const string SND_FIRE1		= "trempler/wpn/photongun_fire2.wav";
const string SND_FIRE2		= "trempler/wpn/froster_firegrenade.wav";
const string SND_RELOAD		= "trempler/wpn/froster_reload.wav";
const string SND_EMPTY		= "buttons/blip3.wav";
const string SND_HIT		= "trempler/wpn/psp_fire.wav";
const string SND_BLAST		= "trempler/wpn/psp_blast.wav";

enum anim_e
{
	ANIM_IDLE = 0,	// idle anims are 0, 1 and 2
	ANIM_SHOOT2 = 3,
	ANIM_SHOOT1 = 4,
	ANIM_RELOAD = 5,
	ANIM_DEPLOY = 6
};

class weapon_propanic_pulserifle : ScriptBasePlayerWeaponEntity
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

		array<string> models = { MODEL_V, MODEL_P, MODEL_W, MODEL_ERROR,
			SPR_SHOT, SPR_TRAIL, SPR_GLOW, SPR_PART, SPR_SMALL, SPR_BIG };
		for( uint i = 0; i < models.length(); i++ )
			g_Game.PrecacheModel( models[i] );

		array<string> sounds = { SND_FIRE1, SND_FIRE2, SND_RELOAD, SND_EMPTY, SND_HIT, SND_BLAST };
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
		bool bResult = self.DefaultDeploy( self.GetV_Model(MODEL_V), self.GetP_Model(MODEL_P), ANIM_DEPLOY, "gauss" );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.5;
		self.m_flTimeWeaponIdle = g_Engine.time + 1.0;
		return bResult;
	}

	void PrimaryAttack()
	{
		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD || self.m_iClip < 1 )
		{
			Dry( 0.3 );
			return;
		}

		Fire( false, 1, 0.3 );
	}

	void SecondaryAttack()
	{
		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD )
		{
			Dry( 1.0 );
			return;
		}

		if( self.m_iClip < SECONDARY_COST )
		{
			// Like the original: reload if there is enough reserve, otherwise beep
			if( m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) >= SECONDARY_COST )
			{
				self.m_flNextSecondaryAttack = g_Engine.time + 1.0;
				Reload();
			}
			else
				Dry( 1.0 );
			return;
		}

		Fire( true, SECONDARY_COST, 1.0 );

		// The original "kickback 20" is a small push to the right
		Math.MakeVectors( m_pPlayer.pev.v_angle );
		m_pPlayer.pev.velocity = m_pPlayer.pev.velocity + g_Engine.v_right * 20;
	}

	private void Dry( float delay )
	{
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, SND_EMPTY, 1.0, ATTN_NORM );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + delay;
	}

	private void Fire( bool bBig, int iCost, float flCooldown )
	{
		self.m_iClip -= iCost;

		m_pPlayer.m_iWeaponVolume = NORMAL_GUN_VOLUME;
		m_pPlayer.m_iWeaponFlash = BRIGHT_GUN_FLASH;
		m_pPlayer.SetAnimation( PLAYER_ATTACK1 );
		self.SendWeaponAnim( bBig ? ANIM_SHOOT2 : ANIM_SHOOT1 );
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, bBig ? SND_FIRE2 : SND_FIRE1, 1.0, ATTN_NORM );

		Math.MakeVectors( m_pPlayer.pev.v_angle );
		Vector vecStart = m_pPlayer.GetGunPosition() + g_Engine.v_right * 8 - g_Engine.v_up * 10 + g_Engine.v_forward * 16;
		Vector vecDir = g_Engine.v_forward;

		// Primary has 3 degrees of spread
		if( !bBig )
		{
			float flRadius = tan( 3.0 * Math.PI / 180.0 ) * sqrt( Math.RandomFloat(0, 1) );
			float flAngle = Math.RandomFloat( 0, 2 * Math.PI );
			vecDir = (vecDir + g_Engine.v_right * (cos(flAngle) * flRadius) + g_Engine.v_up * (sin(flAngle) * flRadius)).Normalize();
		}

		CBaseEntity@ pShot = g_EntityFuncs.Create( "propanicpulserifle_projectile", vecStart, g_vecZero, true, m_pPlayer.edict() );
		pShot.pev.iuser1 = bBig ? 1 : 0;
		pShot.pev.velocity = vecDir * (bBig ? 2000 : 4000);
		g_EntityFuncs.DispatchSpawn( pShot.edict() );

		if( !bBig )
			DynamicLight( m_pPlayer.pev.origin + g_Engine.v_forward * 50, 1, 255, 0, 4, 5, 10 );

		if( self.m_iClip <= 0 && m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			m_pPlayer.SetSuitUpdate( "!HEV_AMO0", false, 0 );

		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + flCooldown;
		self.m_flTimeWeaponIdle = g_Engine.time + Math.RandomFloat( 10, 15 );
	}

	void Reload()
	{
		if( self.m_iClip >= MAX_CLIP || m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			return;

		if( self.DefaultReload( MAX_CLIP, ANIM_RELOAD, 3.0, 0 ) )
		{
			g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_VOICE, SND_RELOAD, 1.0, ATTN_NORM );
			self.m_flTimeWeaponIdle = g_Engine.time + 5;
			BaseClass.Reload();
		}
	}

	void WeaponIdle()
	{
		self.ResetEmptySound();

		if( self.m_flTimeWeaponIdle > g_Engine.time )
			return;

		self.SendWeaponAnim( ANIM_IDLE + Math.RandomLong(0, 2) );
		self.m_flTimeWeaponIdle = g_Engine.time + 5;
	}
}

// pev.iuser1: 0 = bouncing primary shot, 1 = big secondary shot
class propanicpulserifle_projectile : ScriptBaseEntity
{
	private EHandle m_hSprite;
	private float m_flNextBounceEffect;

	private bool IsBig() { return pev.iuser1 == 1; }

	void Spawn()
	{
		bool bBig = IsBig();
		float flSize = bBig ? 4 : 2;

		pev.movetype = MOVETYPE_BOUNCE;
		pev.solid = SOLID_BBOX;
		g_EntityFuncs.SetModel( self, MODEL_ERROR );
		g_EntityFuncs.SetSize( self.pev, Vector(-flSize, -flSize, -flSize), Vector(flSize, flSize, flSize) );
		g_EntityFuncs.SetOrigin( self, pev.origin );

		pev.gravity = 0.8;
		pev.friction = 0.25;
		pev.rendermode = kRenderTransColor;
		pev.renderamt = 0;

		dictionary keys;
		keys["origin"] = pev.origin.ToString();
		keys["model"] = SPR_SHOT;
		keys["rendermode"] = "5";
		keys["renderamt"] = "255";
		keys["rendercolor"] = "0 0 0";
		keys["scale"] = bBig ? "1.1" : "0.2";

		CBaseEntity@ pSprite = g_EntityFuncs.CreateEntity( "env_sprite", keys, true );
		pSprite.pev.movetype = MOVETYPE_FOLLOW;
		@pSprite.pev.aiment = self.edict();
		m_hSprite = pSprite;

		NetworkMessage trail( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			trail.WriteByte( TE_BEAMFOLLOW );
			trail.WriteShort( self.entindex() );
			trail.WriteShort( g_EngineFuncs.ModelIndex(SPR_TRAIL) );
			trail.WriteByte( bBig ? 4 : 3 );	// life
			trail.WriteByte( bBig ? 20 : 5 );	// width
			trail.WriteByte( 255 );
			trail.WriteByte( 0 );
			trail.WriteByte( 4 );
			trail.WriteByte( 255 );
		trail.End();

		// Only the primary shot has a lifetime
		pev.dmgtime = bBig ? 0.0 : g_Engine.time + 2.5;
		pev.nextthink = g_Engine.time + 0.05;
	}

	void UpdateOnRemove()
	{
		if( m_hSprite.IsValid() )
			g_EntityFuncs.Remove( m_hSprite.GetEntity() );

		BaseClass.UpdateOnRemove();
	}

	void Think()
	{
		if( pev.dmgtime > 0 && g_Engine.time >= pev.dmgtime )
		{
			SmallBlast();
			g_EntityFuncs.Remove( self );
			return;
		}

		if( !self.IsInWorld() )
		{
			g_EntityFuncs.Remove( self );
			return;
		}

		if( g_EngineFuncs.PointContents(pev.origin) == CONTENTS_WATER )
			pev.velocity = pev.velocity * 0.6;

		pev.nextthink = g_Engine.time + 0.05;
	}

	void Touch( CBaseEntity@ pOther )
	{
		if( pev.iuser2 == 1 )	// already spent
			return;

		Vector vecDir = pev.velocity.Normalize();
		pev.velocity = pev.velocity * 0.75;

		DirectDamage( pOther, vecDir );

		if( !IsBig() )
		{
			// Bounces off everything, small blast at most every 0.5 seconds
			if( m_flNextBounceEffect < g_Engine.time )
			{
				m_flNextBounceEffect = g_Engine.time + 0.5;
				SmallBlast();
			}
			return;
		}

		if( pOther.IsMonster() && !pOther.IsMachine() )
			pOther.pev.velocity = pOther.pev.velocity + vecDir * 40;

		pev.iuser2 = 1;
		BigBlast();
		g_EntityFuncs.Remove( self );
	}

	private void DirectDamage( CBaseEntity@ pOther, const Vector& in vecDir )
	{
		CBaseEntity@ pOwner = g_EntityFuncs.Instance( pev.owner );

		if( pOwner is null || pOther.entindex() == 0 || pOther.pev.takedamage == DAMAGE_NO )
			return;

		TraceResult tr;
		g_Utility.TraceLine( pev.origin - vecDir * 8, pev.origin + vecDir * 64, dont_ignore_monsters, self.edict(), tr );

		Vector vecOldVelocity = pOther.pev.velocity;

		g_WeaponFuncs.ClearMultiDamage();
		pOther.TraceAttack( pOwner.pev, IsBig() ? 160 : 30, vecDir, tr, DMG_SHOCK | DMG_ENERGYBEAM );
		g_WeaponFuncs.ApplyMultiDamage( pOwner.pev, pOwner.pev );

		pOther.pev.velocity = vecOldVelocity;
	}

	// Looks for the surface that was hit, for decals and explosion offset
	private bool FindSurface( TraceResult& out tr )
	{
		Vector vecDir = pev.velocity.Length() > 0 ? pev.velocity.Normalize() : Vector(0, 0, -1);
		g_Utility.TraceLine( pev.origin - vecDir * 8, pev.origin + vecDir * 32, ignore_monsters, self.edict(), tr );
		return tr.flFraction < 1.0 && tr.pHit !is null;
	}

	// Effect "boomshockrifle_fx"
	private void SmallBlast()
	{
		Vector pos = pev.origin;
		TraceResult tr;
		bool bHit = FindSurface( tr );
		Vector normal = bHit ? tr.vecPlaneNormal : Vector(0, 0, 1);

		Explosion( bHit ? pos + normal * 1 : pos, SPR_SMALL, 15, 20, 3, 128 );
		DynamicLight( pos, 12, 255, 2, 6, 4, 25 );
		DynamicLight( pos, 5, 249, 238, 238, 6, 30 );
		GlowSprite( pos, 2, 7 );
		Particles( pos, normal, 2, 2, 20 );
		Streaks( pos, normal, 15, 350, 200 );
		if( bHit )
			Decal( tr, "{blood" + Math.RandomLong(1, 8) );
		g_SoundSystem.PlaySound( self.edict(), CHAN_STATIC, SND_HIT, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );
	}

	// Effect "boomshockrifle_fx2", followed by "boomshockrifle_fx3"
	private void BigBlast()
	{
		Vector pos = pev.origin;
		TraceResult tr;
		bool bHit = FindSurface( tr );
		Vector normal = bHit ? tr.vecPlaneNormal : Vector(0, 0, 1);

		Explosion( bHit ? pos + normal * 18 : pos, SPR_BIG, 30, 25, 200, 320 );
		DynamicLight( pos, 30, 255, 0, 0, 16, 25 );
		DynamicLight( pos, 15, 255, 194, 8, 20, 25 );
		GlowSprite( pos, 8, 30 );
		Particles( pos, normal, 15, 6, 45 );
		Streaks( pos, normal, 30, 555, 300 );
		if( bHit )
			Decal( tr, "{bigblood" + Math.RandomLong(1, 2) );
		g_SoundSystem.PlaySound( self.edict(), CHAN_STATIC, SND_BLAST, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );

		// fx3 is only a large sprite, no damage
		Explosion( bHit ? pos + normal * 30 : pos, SPR_SMALL, 70, 20, 0, 0 );
	}

	private void Explosion( const Vector& in pos, const string& in sprite, int scale, int fps, float flDamage, float flRadius )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_EXPLOSION );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteShort( g_EngineFuncs.ModelIndex(sprite) );
			m.WriteByte( scale );
			m.WriteByte( fps );
			m.WriteByte( TE_EXPLFLAG_NODLIGHTS | TE_EXPLFLAG_NOSOUND );
		m.End();

		CBaseEntity@ pOwner = g_EntityFuncs.Instance( pev.owner );
		if( pOwner !is null && flDamage > 0 )
			g_WeaponFuncs.RadiusDamage( pos, self.pev, pOwner.pev, flDamage, flRadius, CLASS_NONE, DMG_BLAST | DMG_ENERGYBEAM | DMG_ALWAYSGIB );
	}

	private void GlowSprite( const Vector& in pos, int life, int scale )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_GLOWSPRITE );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteShort( g_EngineFuncs.ModelIndex(SPR_GLOW) );
			m.WriteByte( life );
			m.WriteByte( scale );
			m.WriteByte( 255 );
		m.End();
	}

	private void Particles( const Vector& in pos, const Vector& in normal, int count, int scale, int speed )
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
			m.WriteShort( g_EngineFuncs.ModelIndex(SPR_PART) );
			m.WriteByte( count );
			m.WriteByte( 0 );			// life
			m.WriteByte( scale );
			m.WriteByte( speed / 2 );	// random speed
			m.WriteByte( speed );
		m.End();
	}

	private void Streaks( const Vector& in pos, const Vector& in normal, int count, int speed, int noise )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_STREAK_SPLASH );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteCoord( normal.x );
			m.WriteCoord( normal.y );
			m.WriteCoord( normal.z );
			m.WriteByte( 150 );		// color
			m.WriteShort( count );
			m.WriteShort( speed );
			m.WriteShort( noise );
		m.End();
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

void Register()
{
	g_CustomEntityFuncs.RegisterCustomEntity( "propanicpulserifle::propanicpulserifle_projectile", "propanicpulserifle_projectile" );
	g_CustomEntityFuncs.RegisterCustomEntity( "propanicpulserifle::weapon_propanic_pulserifle", WEAPON_NAME );
	g_ItemRegistry.RegisterWeapon( WEAPON_NAME, "trempler/wpn", "556", "", "ammo_556" );
}

} // namespace pulserifle

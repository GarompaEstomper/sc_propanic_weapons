// SUPERSHOT (former internal name) now Nailgun - standalone AngelScript port of the weapon_custom_supershot
// Do not load it together with a weapon_custom entity that uses the same classname.
namespace propanicnailgun
{

const string WEAPON_NAME	= "weapon_propanic_nailgun";
const int SLOT				= 5;	// 0-based, HUD slot 4
const int POSITION			= 10;	// original used -1 (automatic)
const int WEIGHT			= 5;
const int MAX_CLIP			= 64;
const int DEFAULT_GIVE		= 600;
const int MAX_CARRY			= 600;
const int SECONDARY_COST	= 8;

const string MODEL_V		= "models/trempler/wpn/v_nailgun.mdl";
const string MODEL_P		= "models/trempler/wpn/p_nailgun.mdl";
const string MODEL_W		= "models/trempler/wpn/w_nailgun.mdl";
const string MODEL_NADE		= "models/trempler/wpn/w_rg6_grenade.mdl";
const string MODEL_ERROR	= "models/error.mdl";	// invisible hitbox of the primary shot
const string MODEL_GIB		= "models/shrapnel.mdl";

const string SPR_SHOT		= "sprites/nhth1.spr";
const string SPR_TRAIL		= "sprites/smoke_blk.spr";
const string SPR_GLOW		= "sprites/glow04.spr";
const string SPR_EXPLODE	= "sprites/trempler/wpn/iexplox.spr";

const string SND_FIRE		= "trempler/wpn/photongun_fire.wav";
const string SND_RELOAD		= "trempler/wpn/plasmarifle_reload.wav";
const string SND_EMPTY1		= "trempler/wpn/hiss1.wav";
const string SND_EMPTY2		= "buttons/blip3.wav";
const string SND_HIT		= "weapons/debris3.wav";
const string SND_BLAST		= "debris/beamstart9.wav";

enum anim_e
{
	ANIM_IDLE = 0,
	ANIM_SHOOT1 = 1,
	ANIM_SHOOT2 = 3,
	ANIM_DEPLOY = 5,
	ANIM_RELOAD = 7
};

class weapon_propanic_nailgun : ScriptBasePlayerWeaponEntity
{
	private bool m_bAltAnim;

	protected CBasePlayer@ m_pPlayer
	{
		get const { return cast<CBasePlayer@>(self.m_hPlayer.GetEntity()); }
		set { self.m_hPlayer = EHandle(@value); }
	}

	void Spawn()
	{
		Precache();
		g_EntityFuncs.SetModel( self, self.GetW_Model(MODEL_W) );
		self.m_iDefaultAmmo = DEFAULT_GIVE;
		self.m_bExclusiveHold = true;
		self.FallInit();
	}

	void Precache()
	{
		self.PrecacheCustomModels();

		array<string> models = { MODEL_V, MODEL_P, MODEL_W, MODEL_NADE, MODEL_ERROR, MODEL_GIB,
			SPR_SHOT, SPR_TRAIL, SPR_GLOW, SPR_EXPLODE };
		for( uint i = 0; i < models.length(); i++ )
			g_Game.PrecacheModel( models[i] );

		array<string> sounds = { SND_FIRE, SND_RELOAD, SND_EMPTY1, SND_EMPTY2, SND_HIT, SND_BLAST };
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
		bool bResult = self.DefaultDeploy( self.GetV_Model(MODEL_V), self.GetP_Model(MODEL_P), ANIM_DEPLOY, "shotgun" );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.5;
		self.m_flTimeWeaponIdle = g_Engine.time + 1.0;
		return bResult;
	}

	void PrimaryAttack()
	{
		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD || self.m_iClip < 1 )
		{
			Dry( SND_EMPTY1, 0.3 );
			return;
		}

		Fire( false, 1, 0.1 );
	}

	void SecondaryAttack()
	{
		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD )
		{
			Dry( SND_EMPTY2, 1.0 );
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
				Dry( SND_EMPTY2, 1.0 );
			return;
		}

		Fire( true, SECONDARY_COST, 1.0 );

		// The original "kickback 5" is a tiny push to the right
		Math.MakeVectors( m_pPlayer.pev.v_angle );
		m_pPlayer.pev.velocity = m_pPlayer.pev.velocity + g_Engine.v_right * 5;
	}

	private void Dry( const string& in sound, float delay )
	{
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, sound, 1.0, ATTN_NORM );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + delay;
	}

	private void Fire( bool bGrenade, int iCost, float flCooldown )
	{
		self.m_iClip -= iCost;

		m_pPlayer.m_iWeaponVolume = NORMAL_GUN_VOLUME;
		m_pPlayer.m_iWeaponFlash = BRIGHT_GUN_FLASH;
		m_pPlayer.SetAnimation( PLAYER_ATTACK1 );

		m_bAltAnim = !m_bAltAnim;
		self.SendWeaponAnim( m_bAltAnim ? ANIM_SHOOT2 : ANIM_SHOOT1 );
		g_SoundSystem.EmitSound( m_pPlayer.edict(), m_bAltAnim ? CHAN_WEAPON : CHAN_VOICE, SND_FIRE, 1.0, ATTN_NORM );

		Math.MakeVectors( m_pPlayer.pev.v_angle );
		Vector vecStart = m_pPlayer.GetGunPosition() + g_Engine.v_right * 6 + g_Engine.v_forward * 16;
		Vector vecVelocity = g_Engine.v_forward * (bGrenade ? 1200 : 3000);

		CBaseEntity@ pShot = g_EntityFuncs.Create( "propanicnailgun_projectile", vecStart, g_vecZero, true, m_pPlayer.edict() );
		pShot.pev.iuser1 = bGrenade ? 1 : 0;
		pShot.pev.velocity = vecVelocity;
		g_EntityFuncs.DispatchSpawn( pShot.edict() );

		DynamicLight( m_pPlayer.pev.origin + g_Engine.v_forward * 50, 1, 255, 255, 255, 5, 10 );
		m_pPlayer.pev.punchangle.x = -Math.RandomFloat( -2, 2 );

		if( self.m_iClip <= 0 && m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			m_pPlayer.SetSuitUpdate( "!HEV_AMO0", false, 0 );

		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + flCooldown;
		self.m_flTimeWeaponIdle = g_Engine.time + Math.RandomFloat( 10, 15 );
	}

	void Reload()
	{
		if( self.m_iClip >= MAX_CLIP || m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			return;

		if( self.DefaultReload( MAX_CLIP, ANIM_RELOAD, 4.5, 0 ) )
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

		self.SendWeaponAnim( ANIM_IDLE );
		self.m_flTimeWeaponIdle = g_Engine.time + 5;
	}
}

// pev.iuser1: 0 = primary shot, 1 = bouncing grenade
class propanicnailgun_projectile : ScriptBaseEntity
{
	private EHandle m_hSprite;
	private float m_flNextBounceEffect;

	private bool IsGrenade() { return pev.iuser1 == 1; }

	void Spawn()
	{
		bool bGrenade = IsGrenade();

		pev.movetype = bGrenade ? MOVETYPE_BOUNCE : MOVETYPE_FLY;
		pev.solid = SOLID_BBOX;
		g_EntityFuncs.SetModel( self, bGrenade ? MODEL_NADE : MODEL_ERROR );
		g_EntityFuncs.SetSize( self.pev, Vector(-4, -4, -4), Vector(4, 4, 4) );
		g_EntityFuncs.SetOrigin( self, pev.origin );
		g_EngineFuncs.VecToAngles( pev.velocity, pev.angles );

		if( bGrenade )
		{
			pev.gravity = 1.8;
			pev.friction = 0.3;
		}
		else
		{
			pev.rendermode = kRenderTransColor;
			pev.renderamt = 0;
		}

		AttachSprite( bGrenade ? 0.1 : 0.2 );

		NetworkMessage trail( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			trail.WriteByte( TE_BEAMFOLLOW );
			trail.WriteShort( self.entindex() );
			trail.WriteShort( g_EngineFuncs.ModelIndex(SPR_TRAIL) );
			trail.WriteByte( bGrenade ? 3 : 2 );	// life
			trail.WriteByte( bGrenade ? 5 : 4 );	// width
			trail.WriteByte( 255 );
			trail.WriteByte( 255 );
			trail.WriteByte( 255 );
			trail.WriteByte( 255 );
		trail.End();

		pev.dmgtime = g_Engine.time + (bGrenade ? 3.0 : 4.0);
		pev.nextthink = g_Engine.time + 0.05;
	}

	private void AttachSprite( float flScale )
	{
		dictionary keys;
		keys["origin"] = pev.origin.ToString();
		keys["model"] = SPR_SHOT;
		keys["rendermode"] = "5";
		keys["renderamt"] = "200";
		keys["rendercolor"] = "255 255 255";
		keys["scale"] = "" + flScale;

		CBaseEntity@ pSprite = g_EntityFuncs.CreateEntity( "env_sprite", keys, true );
		pSprite.pev.movetype = MOVETYPE_FOLLOW;
		@pSprite.pev.aiment = self.edict();
		m_hSprite = pSprite;
	}

	void UpdateOnRemove()
	{
		if( m_hSprite.IsValid() )
			g_EntityFuncs.Remove( m_hSprite.GetEntity() );

		BaseClass.UpdateOnRemove();
	}

	void Think()
	{
		if( g_Engine.time >= pev.dmgtime )
		{
			// The primary shot just vanishes, the grenade explodes
			if( IsGrenade() )
				BlastEffect();

			g_EntityFuncs.Remove( self );
			return;
		}

		if( pev.velocity.Length() > 0 )
			g_EngineFuncs.VecToAngles( pev.velocity, pev.angles );

		pev.nextthink = g_Engine.time + 0.05;
	}

	void Touch( CBaseEntity@ pOther )
	{
		if( pev.iuser2 == 1 )	// already spent
			return;

		bool bWorld = pOther.IsBSPModel();
		Vector vecDir = pev.velocity.Normalize();

		if( IsGrenade() )
			pev.velocity = pev.velocity * 0.7;

		DirectDamage( pOther, vecDir );

		if( bWorld && IsGrenade() )
		{
			// Bounce: effect at most once every 6 seconds
			if( m_flNextBounceEffect < g_Engine.time )
			{
				m_flNextBounceEffect = g_Engine.time + 6;
				HitEffect();
			}
			return;
		}

		if( IsGrenade() )
		{
			if( pOther.IsMonster() && !pOther.IsMachine() )
				pOther.pev.velocity = pOther.pev.velocity + vecDir * 30;

			BlastEffect();
		}
		else
			HitEffect();

		pev.iuser2 = 1;
		g_EntityFuncs.Remove( self );
	}

	private void DirectDamage( CBaseEntity@ pOther, const Vector& in vecDir )
	{
		CBaseEntity@ pOwner = g_EntityFuncs.Instance( pev.owner );

		if( pOwner is null || pOther.entindex() == 0 || pOther.pev.takedamage == DAMAGE_NO )
			return;

		float flDamage = IsGrenade() ? 20 : 15;
		int iType = IsGrenade() ? (DMG_SONIC | DMG_BLAST | DMG_ALWAYSGIB) : (DMG_SONIC | DMG_ENERGYBEAM);

		TraceResult tr;
		g_Utility.TraceLine( pev.origin - vecDir * 8, pev.origin + vecDir * 64, dont_ignore_monsters, self.edict(), tr );

		Vector vecOldVelocity = pOther.pev.velocity;

		g_WeaponFuncs.ClearMultiDamage();
		pOther.TraceAttack( pOwner.pev, flDamage, vecDir, tr, iType );
		g_WeaponFuncs.ApplyMultiDamage( pOwner.pev, pOwner.pev );

		pOther.pev.velocity = vecOldVelocity;
	}

	// Effect "boomshot_fx": visual only, the original has no explosion flag on it
	private void HitEffect()
	{
		Vector pos = pev.origin;

		DynamicLight( pos, 8, 255, 241, 225, 2, 15 );
		DynamicLight( pos, 8, 255, 247, 224, 2, 10 );
		PointEffect( TE_SPARKS, pos );
		GlowSprite( pos, 0, 1 );
		ImplosionAndStreaks( pos, 10, 200, 256 );
		Decal( "{shot" + Math.RandomLong(1, 5) );
		g_SoundSystem.PlaySound( self.edict(), CHAN_STATIC, SND_HIT, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );
	}

	// Effect "boomshot_fx2": the grenade explosion
	private void BlastEffect()
	{
		Vector pos = pev.origin;

		NetworkMessage exp( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			exp.WriteByte( TE_EXPLOSION );
			exp.WriteCoord( pos.x );
			exp.WriteCoord( pos.y );
			exp.WriteCoord( pos.z );
			exp.WriteShort( g_EngineFuncs.ModelIndex(SPR_EXPLODE) );
			exp.WriteByte( 12 );	// scale * 10
			exp.WriteByte( 50 );	// framerate
			exp.WriteByte( TE_EXPLFLAG_NODLIGHTS | TE_EXPLFLAG_NOSOUND );
		exp.End();

		CBaseEntity@ pOwner = g_EntityFuncs.Instance( pev.owner );
		if( pOwner !is null )
			g_WeaponFuncs.RadiusDamage( pos, self.pev, pOwner.pev, 55, 250, CLASS_NONE, DMG_BLAST | DMG_ALWAYSGIB );

		DynamicLight( pos, 25, 255, 241, 225, 3, 20 );
		DynamicLight( pos, 16, 255, 247, 224, 2, 20 );
		PointEffect( TE_SPARKS, pos );
		PointEffect( TE_TELEPORT, pos );
		GlowSprite( pos, 2, 8 );
		ImplosionAndStreaks( pos, 20, 333, 500 );
		Decal( "{mommablob" );
		Gibs( pos );
		g_SoundSystem.PlaySound( self.edict(), CHAN_STATIC, SND_BLAST, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );
	}

	private void PointEffect( int iType, const Vector& in pos )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( iType );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
		m.End();
	}

	private void GlowSprite( const Vector& in pos, int iLife, int iScale )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_GLOWSPRITE );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteShort( g_EngineFuncs.ModelIndex(SPR_GLOW) );
			m.WriteByte( iLife );
			m.WriteByte( iScale );
			m.WriteByte( 255 );
		m.End();
	}

	private void ImplosionAndStreaks( const Vector& in pos, int iCount, int iSpeed, int iNoise )
	{
		NetworkMessage imp( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			imp.WriteByte( TE_IMPLOSION );
			imp.WriteCoord( pos.x );
			imp.WriteCoord( pos.y );
			imp.WriteCoord( pos.z );
			imp.WriteByte( 64 );	// radius
			imp.WriteByte( 16 );	// count
			imp.WriteByte( 0 );		// life
		imp.End();

		NetworkMessage st( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			st.WriteByte( TE_STREAK_SPLASH );
			st.WriteCoord( pos.x );
			st.WriteCoord( pos.y );
			st.WriteCoord( pos.z );
			st.WriteCoord( 0 );
			st.WriteCoord( 0 );
			st.WriteCoord( 1 );
			st.WriteByte( 0 );		// color
			st.WriteShort( iCount );
			st.WriteShort( iSpeed );
			st.WriteShort( iNoise );
		st.End();
	}

	private void Decal( const string& in szDecal )
	{
		Vector vecDir = pev.velocity.Length() > 0 ? pev.velocity.Normalize() : Vector(0, 0, -1);

		TraceResult tr;
		g_Utility.TraceLine( pev.origin - vecDir * 8, pev.origin + vecDir * 32, ignore_monsters, self.edict(), tr );

		if( tr.flFraction >= 1.0 || tr.pHit is null )
			return;

		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_GUNSHOTDECAL );
			m.WriteCoord( tr.vecEndPos.x );
			m.WriteCoord( tr.vecEndPos.y );
			m.WriteCoord( tr.vecEndPos.z );
			m.WriteShort( g_EngineFuncs.IndexOfEdict(tr.pHit) );
			m.WriteByte( g_EngineFuncs.DecalIndex(szDecal) );
		m.End();
	}

	private void Gibs( const Vector& in pos )
	{
		Vector vel = pev.velocity.Normalize() * 15;

		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_BREAKMODEL );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteCoord( 2 );
			m.WriteCoord( 2 );
			m.WriteCoord( 2 );
			m.WriteCoord( vel.x );
			m.WriteCoord( vel.y );
			m.WriteCoord( vel.z );
			m.WriteByte( 50 );		// random speed
			m.WriteShort( g_EngineFuncs.ModelIndex(MODEL_GIB) );
			m.WriteByte( 5 );		// count
			m.WriteByte( 5 );		// life
			m.WriteByte( 2 | 16 );	// material | effects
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
	g_CustomEntityFuncs.RegisterCustomEntity( "propanicnailgun::propanicnailgun_projectile", "propanicnailgun_projectile" );
	g_CustomEntityFuncs.RegisterCustomEntity( "propanicnailgun::weapon_propanic_nailgun", WEAPON_NAME );
	g_ItemRegistry.RegisterWeapon( WEAPON_NAME, "trempler/wpn", "556", "", "ammo_556" );
}

} // namespace nailgun

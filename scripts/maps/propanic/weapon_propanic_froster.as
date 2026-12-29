// RAPEGUN2 (former internal name) now Froster - standalone AngelScript port of weapon_custom_rapegun2
// Primary: rapid, inaccurate zaps. Secondary: a continuous beam while held.
// Do not load it together with a weapon_custom entity that uses the same classname.
namespace propanicfroster
{

const string WEAPON_NAME	= "weapon_propanic_froster";	// original classname, so placed weapons still work
const int SLOT				= 5;	// 0-based, HUD slot 4
const int POSITION			= 13;	// 10 is used by the supershot
const int WEIGHT			= 5;
const int MAX_CLIP			= 60;
const int DEFAULT_GIVE		= 600;
const int MAX_CARRY			= 600;
const int PRIMARY_COST		= 1;
const int SECONDARY_COST	= 5;	// per 0.5 seconds of beam

const string MODEL_V		= "models/trempler/wpn/v_froster.mdl";
const string MODEL_P		= "models/trempler/wpn/p_froster.mdl";
const string MODEL_W		= "models/trempler/wpn/w_froster.mdl";

const string SPR_BEAM		= "sprites/trempler/wpn/bluetrail.spr";
const string SPR_IMPACT		= "sprites/trempler/wpn/anim_spr7.spr";
const string SPR_PART		= "sprites/trempler/wpn/animsparkx.spr";
const string SPR_EXPBLUE	= "sprites/trempler/wpn/exp_blue.spr";

const string SND_ZAP		= "trempler/wpn/smartgun_fire2.wav";
const string SND_STREAM		= "trempler/wpn/gluongun_fire.wav";
const string SND_RELOAD		= "trempler/wpn/gluongun_reload.wav";
const string SND_EMPTY1		= "trempler/wpn/powerdown.wav";
const string SND_EMPTY2		= "buttons/blip3.wav";
const string SND_HIT		= "weapons/shock_impact.wav";
const string SND_HIT2		= "trempler/wpn/gauss_hitxx.wav";

enum anim_e
{
	ANIM_IDLE = 0,	// idle anims are 0 and 1
	ANIM_ZAP = 2,
	ANIM_STREAM = 3,
	ANIM_DEPLOY = 6,
	ANIM_RELOAD = 8
};

class weapon_propanic_froster : ScriptBasePlayerWeaponEntity
{
	private array<EHandle> m_hBeams(2);
	private EHandle m_hImpact;
	private bool m_bStreaming;
	private float m_flStreamStart;
	private float m_flNextDamage;
	private float m_flNextAmmo;
	private float m_flZapEnd;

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

		array<string> models = { MODEL_V, MODEL_P, MODEL_W, SPR_BEAM, SPR_IMPACT, SPR_PART, SPR_EXPBLUE };
		for( uint i = 0; i < models.length(); i++ )
			g_Game.PrecacheModel( models[i] );

		array<string> sounds = { SND_ZAP, SND_STREAM, SND_RELOAD, SND_EMPTY1, SND_EMPTY2, SND_HIT, SND_HIT2 };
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
		bool bResult = self.DefaultDeploy( self.GetV_Model(MODEL_V), self.GetP_Model(MODEL_P), ANIM_DEPLOY, "sniper" );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.5;
		self.m_flTimeWeaponIdle = g_Engine.time + 1.0;
		return bResult;
	}

	void Holster( int skipLocal = 0 )
	{
		StopStream();
		RemoveBeams();
		BaseClass.Holster( skipLocal );
	}

	void UpdateOnRemove()
	{
		StopStream();
		RemoveBeams();
		BaseClass.UpdateOnRemove();
	}

	void PrimaryAttack()
	{
		if( m_bStreaming )
			return;

		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD || self.m_iClip < PRIMARY_COST )
		{
			Dry( SND_EMPTY1 );
			return;
		}

		self.m_iClip -= PRIMARY_COST;
		AttackEffects( ANIM_ZAP );
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, SND_ZAP, 1.0, ATTN_NORM );

		RemoveBeams();
		TraceResult tr;
		Vector vecSrc = Aim( 15.0, 2000, tr );
		CreateBeams( tr.vecEndPos, false );
		UpdateImpact( tr, 0.35 );

		if( tr.flFraction < 1.0 )
		{
			Damage( vecSrc, tr, 45 );
			ZapEffect( tr );
		}

		m_flZapEnd = g_Engine.time + 0.1;
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.1;
		self.m_flTimeWeaponIdle = g_Engine.time + 10;
	}

	void SecondaryAttack()
	{
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.05;

		if( m_bStreaming )
			return;

		if( m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD )
		{
			Dry( SND_EMPTY2 );
			return;
		}

		if( self.m_iClip < SECONDARY_COST )
		{
			if( m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) >= SECONDARY_COST )
				Reload();
			else
				Dry( SND_EMPTY2 );
			return;
		}

		RemoveBeams();
		m_bStreaming = true;
		m_flStreamStart = g_Engine.time;
		m_flNextDamage = 0;
		m_flNextAmmo = g_Engine.time + 0.5;
		self.m_iClip -= SECONDARY_COST;

		AttackEffects( ANIM_STREAM );
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_VOICE, SND_STREAM, 1.0, ATTN_NORM );

		TraceResult tr;
		Aim( 0, 3000, tr );
		CreateBeams( tr.vecEndPos, true );
	}

	// Runs every frame while the weapon is out
	void ItemPreFrame()
	{
		if( m_bStreaming )
			UpdateStream();
		else if( m_flZapEnd > 0 && g_Engine.time >= m_flZapEnd )
			RemoveBeams();

		BaseClass.ItemPreFrame();
	}

	private void UpdateStream()
	{
		if( !m_pPlayer.IsAlive() || (m_pPlayer.pev.button & IN_ATTACK2) == 0 || m_pPlayer.pev.waterlevel == WATERLEVEL_HEAD )
		{
			StopStream();
			return;
		}

		if( g_Engine.time >= m_flNextAmmo )
		{
			if( self.m_iClip < SECONDARY_COST )
			{
				StopStream();
				return;
			}

			self.m_iClip -= SECONDARY_COST;
			m_flNextAmmo = g_Engine.time + 0.5;
			m_pPlayer.SetAnimation( PLAYER_ATTACK1 );
		}

		TraceResult tr;
		Vector vecSrc = Aim( 0, 3000, tr );

		// Both beams pulse between their two looks every 0.25 seconds
		float flElapsed = g_Engine.time - m_flStreamStart;
		float p = (flElapsed % 0.25) / 0.25;
		float q = 1.0 - p;
		p = p*p*p / (p*p*p + q*q*q);
		if( int(flElapsed / 0.25) % 2 == 1 )
			p = 1.0 - p;

		AnimateBeam( 0, tr.vecEndPos, p, 255, 255, 255, 30, 25, 12, 0, 60, 32 );
		AnimateBeam( 1, tr.vecEndPos, p, 185, 248, 255, 15, 15, 30, 8, 66, 32 );
		UpdateImpact( tr, 0.85 );

		if( tr.flFraction < 1.0 && g_Engine.time >= m_flNextDamage )
		{
			m_flNextDamage = g_Engine.time + 0.1;
			Damage( vecSrc, tr, 20 );
			StreamEffect( tr );
		}

		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.05;
		self.m_flTimeWeaponIdle = g_Engine.time + 0.5;
	}

	private void StopStream()
	{
		if( !m_bStreaming )
			return;

		m_bStreaming = false;
		RemoveBeams();

		CBasePlayer@ pPlayer = m_pPlayer;
		if( pPlayer !is null )
			g_SoundSystem.StopSound( pPlayer.edict(), CHAN_VOICE, SND_STREAM );

		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.15;
		self.m_flTimeWeaponIdle = g_Engine.time + 0.2;
	}

	private void AttackEffects( int iAnim )
	{
		m_pPlayer.m_iWeaponVolume = NORMAL_GUN_VOLUME;
		m_pPlayer.m_iWeaponFlash = BRIGHT_GUN_FLASH;
		m_pPlayer.SetAnimation( PLAYER_ATTACK1 );
		self.SendWeaponAnim( iAnim );
		m_pPlayer.pev.punchangle.x = -Math.RandomFloat( -2, 2 );

		Math.MakeVectors( m_pPlayer.pev.v_angle );
		DynamicLight( m_pPlayer.pev.origin + g_Engine.v_forward * 50, 1, 30, 60, 255, 5, 10 );
	}

	// Traces from the eyes and returns the start position
	private Vector Aim( float flSpreadDegrees, float flRange, TraceResult& out tr )
	{
		Math.MakeVectors( m_pPlayer.pev.v_angle );
		Vector vecDir = g_Engine.v_forward;

		if( flSpreadDegrees > 0 )
		{
			float flSpread = flSpreadDegrees * Math.PI / 180.0 * 0.5;
			float x, y;
			g_Utility.GetCircularGaussianSpread( x, y );
			x *= Math.RandomFloat( -flSpread, flSpread );
			y *= Math.RandomFloat( -flSpread, flSpread );
			vecDir = (vecDir + g_Engine.v_right * x + g_Engine.v_up * y).Normalize();
		}

		Vector vecSrc = m_pPlayer.GetGunPosition();
		g_Utility.TraceLine( vecSrc, vecSrc + vecDir * flRange, dont_ignore_monsters, m_pPlayer.edict(), tr );
		return vecSrc;
	}

	private void CreateBeams( const Vector& in vecEnd, bool bStream )
	{
		for( int i = 0; i < 2; i++ )
		{
			CBeam@ pBeam = g_EntityFuncs.CreateBeam( SPR_BEAM, 16 );

			pBeam.SetType( BEAM_ENTPOINT );
			pBeam.SetEndEntity( m_pPlayer );
			pBeam.SetEndAttachment( 1 );
			pBeam.SetStartPos( vecEnd );
			pBeam.SetBrightness( 255 );
			pBeam.SetScrollRate( i == 0 ? 60 : 66 );

			if( i == 0 )
			{
				pBeam.SetColor( 255, 255, 255 );
				pBeam.SetWidth( bStream ? 30 : 7 );
				pBeam.SetNoise( bStream ? 12 : 30 );
			}
			else
			{
				pBeam.SetColor( 185, 248, 255 );
				pBeam.SetWidth( bStream ? 15 : 6 );
				pBeam.SetNoise( bStream ? 30 : 50 );
				if( bStream )
					pBeam.SetFlags( BEAM_FSINE );	// spiral
			}

			pBeam.RelinkBeam();
			m_hBeams[i] = pBeam;
		}
	}

	// r g b is the main color, the other look is black
	private void AnimateBeam( int i, const Vector& in vecEnd, float p, int r, int g, int b,
		int width, int altWidth, int noise, int altNoise, int scroll, int altScroll )
	{
		if( !m_hBeams[i].IsValid() )
			return;

		CBeam@ pBeam = cast<CBeam@>(m_hBeams[i].GetEntity());
		float q = 1.0 - p;

		pBeam.SetStartPos( vecEnd );
		pBeam.SetColor( int(r*q), int(g*q), int(b*q) );
		pBeam.SetWidth( int(width*q + altWidth*p + 0.5) );
		pBeam.SetNoise( int(noise*q + altNoise*p + 0.5) );
		pBeam.SetScrollRate( int(scroll*q + altScroll*p + 0.5) );
		pBeam.RelinkBeam();
	}

	private void UpdateImpact( const TraceResult& in tr, float flScale )
	{
		if( tr.flFraction >= 1.0 )
		{
			if( m_hImpact.IsValid() )
				g_EntityFuncs.Remove( m_hImpact.GetEntity() );
			return;
		}

		if( !m_hImpact.IsValid() )
		{
			CSprite@ pNew = g_EntityFuncs.CreateSprite( SPR_IMPACT, tr.vecEndPos, false );
			pNew.pev.rendermode = kRenderGlow;
			pNew.pev.renderfx = kRenderFxNoDissipation;
			pNew.pev.renderamt = 255;
			pNew.pev.rendercolor = Vector(255, 255, 255);
			pNew.pev.scale = flScale;
			m_hImpact = pNew;
		}

		CSprite@ pSprite = cast<CSprite@>(m_hImpact.GetEntity());
		g_EntityFuncs.SetOrigin( pSprite, tr.vecEndPos );

		if( pSprite.Frames() > 0 )
			pSprite.pev.frame = (pSprite.pev.frame + 30 * g_Engine.frametime) % pSprite.Frames();
	}

	private void RemoveBeams()
	{
		m_flZapEnd = 0;

		for( int i = 0; i < 2; i++ )
		{
			if( m_hBeams[i].IsValid() )
				g_EntityFuncs.Remove( m_hBeams[i].GetEntity() );
		}

		// The impact sprite grows and fades away on its own
		if( m_hImpact.IsValid() )
		{
			CSprite@ pSprite = cast<CSprite@>(m_hImpact.GetEntity());
			pSprite.Expand( 16.0, 512.0 );
			m_hImpact = null;
		}
	}

	private void Damage( const Vector& in vecSrc, TraceResult& in tr, float flDamage )
	{
		CBaseEntity@ pHit = g_EntityFuncs.Instance( tr.pHit );

		if( pHit is null || pHit.entindex() == 0 || pHit.pev.takedamage == DAMAGE_NO )
			return;

		g_WeaponFuncs.ClearMultiDamage();
		pHit.TraceAttack( m_pPlayer.pev, flDamage, (tr.vecEndPos - vecSrc).Normalize(), tr, DMG_SONIC | DMG_ENERGYBEAM );
		g_WeaponFuncs.ApplyMultiDamage( m_pPlayer.pev, m_pPlayer.pev );
	}

	private void Blast( const Vector& in pos, float flDamage, float flRadius, int iType )
	{
		g_WeaponFuncs.RadiusDamage( pos, m_pPlayer.pev, m_pPlayer.pev, flDamage, flRadius, CLASS_NONE, iType );
	}

	// Effect "rape_gun_fx": primary impact
	private void ZapEffect( const TraceResult& in tr )
	{
		Vector pos = tr.vecEndPos;

		Blast( pos + tr.vecPlaneNormal, 3, 128, DMG_BLAST | DMG_ENERGYBEAM );
		DynamicLight( pos, 14, 49, 76, 248, 2, 1 );
		DynamicLight( pos, 8, 169, 254, 249, 6, 60 );
		Sparks( pos );
		Streaks( pos, tr.vecPlaneNormal, 12 );
		PlayAt( pos, SND_HIT );
	}

	// Effect "rape_gun_fx2" followed by "boombox_fx": secondary impact
	private void StreamEffect( const TraceResult& in tr )
	{
		Vector pos = tr.vecEndPos;
		Vector normal = tr.vecPlaneNormal;

		Blast( pos + normal, 3, 128, DMG_BLAST | DMG_ENERGYBEAM );
		DynamicLight( pos, 12, 49, 76, 248, 6, 40 );
		DynamicLight( pos, 10, 169, 254, 249, 6, 60 );
		Sparks( pos );
		Particles( pos, normal );
		Streaks( pos, normal, 8 );
		PlayAt( pos, SND_HIT );

		Vector exp = pos + normal * 8;
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_EXPLOSION );
			m.WriteCoord( exp.x );
			m.WriteCoord( exp.y );
			m.WriteCoord( exp.z );
			m.WriteShort( g_EngineFuncs.ModelIndex(SPR_EXPBLUE) );
			m.WriteByte( 10 );		// scale * 10
			m.WriteByte( 30 );		// framerate
			m.WriteByte( TE_EXPLFLAG_NODLIGHTS | TE_EXPLFLAG_NOSOUND | TE_EXPLFLAG_NOPARTICLES );
		m.End();

		Blast( exp, 6, 50, DMG_BLAST | DMG_ALWAYSGIB );
		Sparks( pos );
		Scorch( tr );
		PlayAt( pos, SND_HIT2 );
	}

	private void Sparks( const Vector& in pos )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_SPARKS );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
		m.End();
	}

	private void Streaks( const Vector& in pos, const Vector& in normal, int count )
	{
		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( TE_STREAK_SPLASH );
			m.WriteCoord( pos.x );
			m.WriteCoord( pos.y );
			m.WriteCoord( pos.z );
			m.WriteCoord( normal.x );
			m.WriteCoord( normal.y );
			m.WriteCoord( normal.z );
			m.WriteByte( 45 );		// color
			m.WriteShort( count );
			m.WriteShort( 666 );	// speed
			m.WriteShort( 160 );	// random speed
		m.End();
	}

	private void Particles( const Vector& in pos, const Vector& in normal )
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
			m.WriteByte( 2 );		// count
			m.WriteByte( 0 );		// life
			m.WriteByte( 1 );		// scale
			m.WriteByte( 12 );		// random speed
			m.WriteByte( 25 );		// speed
		m.End();
	}

	private void Scorch( const TraceResult& in tr )
	{
		CBaseEntity@ pHit = g_EntityFuncs.Instance( tr.pHit );
		if( pHit is null || !pHit.IsBSPModel() )
			return;

		int iEnt = pHit.entindex();

		NetworkMessage m( MSG_BROADCAST, NetworkMessages::SVC_TEMPENTITY );
			m.WriteByte( iEnt == 0 ? TE_WORLDDECAL : TE_DECAL );
			m.WriteCoord( tr.vecEndPos.x );
			m.WriteCoord( tr.vecEndPos.y );
			m.WriteCoord( tr.vecEndPos.z );
			m.WriteByte( g_EngineFuncs.DecalIndex("{ofsmscorch" + Math.RandomLong(1, 3)) );
			if( iEnt != 0 )
				m.WriteShort( iEnt );
		m.End();
	}

	private void Dry( const string& in sound )
	{
		g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_WEAPON, sound, 1.0, ATTN_NORM );
		self.m_flNextPrimaryAttack = self.m_flNextSecondaryAttack = g_Engine.time + 0.5;
	}

	void Reload()
	{
		if( m_bStreaming || self.m_iClip >= MAX_CLIP || m_pPlayer.m_rgAmmo(self.m_iPrimaryAmmoType) <= 0 )
			return;

		if( self.DefaultReload( MAX_CLIP, ANIM_RELOAD, 4.5, 0 ) )
		{
			RemoveBeams();
			g_SoundSystem.EmitSound( m_pPlayer.edict(), CHAN_VOICE, SND_RELOAD, 1.0, ATTN_NORM );
			self.m_flTimeWeaponIdle = g_Engine.time + 5;
			BaseClass.Reload();
		}
	}

	void WeaponIdle()
	{
		self.ResetEmptySound();

		if( m_bStreaming || self.m_flTimeWeaponIdle > g_Engine.time )
			return;

		self.SendWeaponAnim( ANIM_IDLE + Math.RandomLong(0, 1) );
		self.m_flTimeWeaponIdle = g_Engine.time + 5;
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

void PlayAt( const Vector& in pos, const string& in sound )
{
	g_SoundSystem.PlaySound( g_EntityFuncs.IndexEnt(0), CHAN_STATIC, sound, 1.0, ATTN_NORM, 0, PITCH_NORM, 0, true, pos );
}

void Register()
{
	g_CustomEntityFuncs.RegisterCustomEntity( "propanicfroster::weapon_propanic_froster", WEAPON_NAME );
	g_ItemRegistry.RegisterWeapon( WEAPON_NAME, "trempler/wpn", "556", "", "ammo_556" );
}

} // namespace froster

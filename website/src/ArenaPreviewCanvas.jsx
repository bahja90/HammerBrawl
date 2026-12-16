import React, { useEffect, useRef, useState } from 'react';
import { ELEMENTAL_WEAPONS, WORLDS } from './data';

const PLAYABLE_HEROES = [
  {
    id: 'saudi',
    name: 'Fahad',
    flag: '🇸🇦',
    region: 'Gulf',
    ultEmoji: '🦅',
    ultName: 'FALCON DIVE',
    ultColor: '#FFD166',
    cry: 'KAFU!',
    robe: '#F8FAFC',
    trim: '#FFD166',
    head: '#D62828',
    hammer: '#1E1916',
    portrait: '/assets/portraits/saudi.jpg',
  },
  {
    id: 'syrian',
    name: 'Kareem',
    flag: '🇸🇾',
    region: 'Levant',
    ultEmoji: '⚔️',
    ultName: 'DAMASCUS WHIRLWIND',
    ultColor: '#38BDF8',
    cry: 'YA SALAM!',
    robe: '#6B1D2F',
    trim: '#E9C46A',
    head: '#1F2430',
    hammer: '#6B1D2F',
    portrait: '/assets/portraits/syrian.jpg',
  },
  {
    id: 'egyptian',
    name: 'Tarek',
    flag: '🇪🇬',
    region: 'Nile',
    ultEmoji: '☀️',
    ultName: 'PHARAOH SUNBURST',
    ultColor: '#FF9F1C',
    cry: 'YALLA!',
    robe: '#1D4E89',
    trim: '#FFD166',
    head: '#B91C1C',
    hammer: '#1D4E89',
    portrait: '/assets/portraits/egyptian.jpg',
  },
  {
    id: 'moroccan',
    name: 'Youssef',
    flag: '🇲🇦',
    region: 'Maghreb',
    ultEmoji: '⛰️',
    ultName: 'ATLAS SHOCKWAVE',
    ultColor: '#10B981',
    cry: 'SAHA!',
    robe: '#0F6B5B',
    trim: '#FFD166',
    head: '#D62828',
    hammer: '#0F6B5B',
    portrait: '/assets/portraits/moroccan.jpg',
  },
  {
    id: 'somali',
    name: 'Hassan',
    flag: '🇸🇴',
    region: 'Horn',
    ultEmoji: '🌊',
    ultName: 'OCEAN SURGE',
    ultColor: '#00BBF9',
    cry: 'WARYAA!',
    robe: '#0F766E',
    trim: '#F59E0B',
    head: '#E0F2FE',
    hammer: '#0F766E',
    portrait: '/assets/portraits/somali.jpg',
  },
];

// Lightweight Web Audio API arcade SFX synthesizer (zero external assets, strictly user-gesture gated!)
function createWebSFX() {
  let ctx = null;
  let unlocked = false;
  if (typeof window !== 'undefined') {
    const unlock = () => {
      unlocked = true;
      if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => {});
    };
    window.addEventListener('pointerdown', unlock, { once: true, passive: true });
    window.addEventListener('keydown', unlock, { once: true, passive: true });
  }
  const ensure = () => {
    if (!unlocked && !(typeof navigator !== 'undefined' && navigator.userActivation?.hasBeenActive)) {
      return null;
    }
    if (!ctx && typeof window !== 'undefined') {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (AC) ctx = new AC();
    }
    if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => {});
    return ctx && ctx.state === 'running' ? ctx : null;
  };
  return (kind) => {
    const ac = ensure();
    if (!ac) return;
    const now = ac.currentTime;
    const osc = ac.createOscillator();
    const gain = ac.createGain();
    osc.connect(gain);
    gain.connect(ac.destination);

    if (kind === 'hit') {
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(190, now);
      osc.frequency.exponentialRampToValueAtTime(55, now + 0.14);
      gain.gain.setValueAtTime(0.18, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.15);
      osc.start(now);
      osc.stop(now + 0.16);
    } else if (kind === 'parry' || kind === 'clash') {
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(kind === 'parry' ? 1240 : 940, now);
      osc.frequency.exponentialRampToValueAtTime(1780, now + 0.18);
      gain.gain.setValueAtTime(0.2, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.22);
      osc.start(now);
      osc.stop(now + 0.23);
    } else if (kind === 'ult') {
      osc.type = 'square';
      osc.frequency.setValueAtTime(140, now);
      osc.frequency.exponentialRampToValueAtTime(420, now + 0.12);
      osc.frequency.exponentialRampToValueAtTime(65, now + 0.42);
      gain.gain.setValueAtTime(0.22, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.44);
      osc.start(now);
      osc.stop(now + 0.45);
    } else if (kind === 'ko') {
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(320, now);
      osc.frequency.exponentialRampToValueAtTime(48, now + 0.34);
      gain.gain.setValueAtTime(0.22, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.36);
      osc.start(now);
      osc.stop(now + 0.37);
    } else if (kind === 'jump') {
      osc.type = 'sine';
      osc.frequency.setValueAtTime(260, now);
      osc.frequency.exponentialRampToValueAtTime(540, now + 0.09);
      gain.gain.setValueAtTime(0.1, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.1);
      osc.start(now);
      osc.stop(now + 0.11);
    }
  };
}

/**
 * Hammer Brawl v0.21 — Full Playable Browser Mini-Brawl
 * - Switch between all 5 Regional Heroes & Ultimates on the fly!
 * - Perfect Dash-Parry (Shift), Hammer Clashes, Moon Gravity toggle, Web Audio SFX toggle,
 *   5 Elemental Weapons, Stage Hazards & 3D Portrait K.O. Cut-Ins!
 */
export default function ArenaPreviewCanvas({ worldIndex, activeElementIndex }) {
  const canvasRef = useRef(null);
  const [playableMode, setPlayableMode] = useState(true);
  const [heroIdx, setHeroIdx] = useState(0);
  const [sfxEnabled, setSfxEnabled] = useState(true);
  const [moonGravity, setMoonGravity] = useState(false);
  const [hud, setHud] = useState({ hp: 10, rage: 45, kos: 0, parries: 0, combo: 0, koFlash: null });

  const playableRef = useRef(true);
  const heroIdxRef = useRef(0);
  const sfxRef = useRef(true);
  const moonRef = useRef(false);
  const playSfxRef = useRef(null);
  if (!playSfxRef.current) playSfxRef.current = createWebSFX();

  const controlsRef = useRef({
    left: false,
    right: false,
    drop: false,
    jumpQueued: false,
    smashQueued: false,
    dashQueued: false,
    ultQueued: false,
  });

  const makeInitialFighters = (elemIdx, hIdx) => {
    const hero = PLAYABLE_HEROES[hIdx] || PLAYABLE_HEROES[0];
    return [
      {
        id: 'player',
        isPlayer: true,
        hero,
        name: hero.name,
        flag: hero.flag,
        x: 190,
        y: 256,
        vx: 0,
        vy: 0,
        hp: 10,
        maxHp: 10,
        rage: 45,
        facing: 1,
        jumpsLeft: 2,
        grounded: false,
        dropTimer: 0,
        swing: 0,
        swingCd: 0,
        dashCd: 0,
        parryTimer: 0,
        stunTimer: 0,
        ultTimer: 0,
        hitFlash: 0,
        respawn: 0,
        robe: hero.robe,
        trim: hero.trim,
        head: hero.head,
        hammer: hero.hammer,
        elem: elemIdx,
        portrait: hero.portrait,
      },
      {
        id: 'bot1',
        isPlayer: false,
        name: 'Othman',
        flag: '🇸🇩',
        x: 560,
        y: 256,
        vx: -90,
        vy: 0,
        hp: 10,
        maxHp: 10,
        rage: 0,
        facing: -1,
        jumpsLeft: 2,
        grounded: false,
        dropTimer: 0,
        swing: 0,
        swingCd: 0.5,
        dashCd: 0,
        parryTimer: 0,
        stunTimer: 0,
        ultTimer: 0,
        hitFlash: 0,
        respawn: 0,
        robe: '#FFFFFF',
        trim: '#E6B800',
        head: '#FFFFFF',
        hammer: '#C99A4B',
        elem: 1,
        portrait: '/assets/portraits/sudanese.jpg',
      },
      {
        id: 'bot2',
        isPlayer: false,
        name: 'Zayed',
        flag: '🇦🇪',
        x: 380,
        y: 120,
        vx: 85,
        vy: 0,
        hp: 10,
        maxHp: 10,
        rage: 0,
        facing: 1,
        jumpsLeft: 2,
        grounded: false,
        dropTimer: 0,
        swing: 0,
        swingCd: 0.75,
        dashCd: 0,
        parryTimer: 0,
        stunTimer: 0,
        ultTimer: 0,
        hitFlash: 0,
        respawn: 0,
        robe: '#1B2845',
        trim: '#FFD166',
        head: '#F8FAFC',
        hammer: '#1B2845',
        elem: 3,
        portrait: '/assets/portraits/emirati.jpg',
      },
      {
        id: 'bot3',
        isPlayer: false,
        name: 'Ali',
        flag: '🇮🇶',
        x: 640,
        y: 120,
        vx: -85,
        vy: 0,
        hp: 10,
        maxHp: 10,
        rage: 0,
        facing: -1,
        jumpsLeft: 2,
        grounded: false,
        dropTimer: 0,
        swing: 0,
        swingCd: 1.0,
        dashCd: 0,
        parryTimer: 0,
        stunTimer: 0,
        ultTimer: 0,
        hitFlash: 0,
        respawn: 0,
        robe: '#4A3222',
        trim: '#D4A017',
        head: '#2563EB',
        hammer: '#4A3222',
        elem: 4,
        portrait: '/assets/portraits/iraqi.jpg',
      },
    ];
  };

  const stateRef = useRef({
    mouse: { x: 0.5, y: 0.5, inside: false },
    shockwaves: [],
    sparks: [],
    floatingTexts: [],
    shake: 0,
    kos: 0,
    parries: 0,
    combo: 0,
    comboTimer: 0,
    portalCd: 0,
    koCutIn: null,
    hazard: { phase: 'idle', timer: 5.5, y: 215, hitCd: 0 },
    fighters: makeInitialFighters(activeElementIndex, 0),
    pickup: { x: 390, y: 182, elemIdx: activeElementIndex, cooldown: 0 },
  });

  useEffect(() => { playableRef.current = playableMode; }, [playableMode]);
  useEffect(() => { sfxRef.current = sfxEnabled; }, [sfxEnabled]);
  useEffect(() => { moonRef.current = moonGravity; }, [moonGravity]);

  useEffect(() => {
    heroIdxRef.current = heroIdx;
    const hero = PLAYABLE_HEROES[heroIdx] || PLAYABLE_HEROES[0];
    const p = stateRef.current.fighters[0];
    if (p) {
      p.hero = hero;
      p.name = hero.name;
      p.flag = hero.flag;
      p.robe = hero.robe;
      p.trim = hero.trim;
      p.head = hero.head;
      p.hammer = hero.hammer;
      p.portrait = hero.portrait;
      p.rage = Math.max(p.rage, 75); // Quick preview charge so visitors can test every Regional Ultimate right away!
      stateRef.current.floatingTexts.push({
        x: p.x,
        y: p.y - 36,
        text: `${hero.ultEmoji} ${hero.name.toUpperCase()} READY!`,
        color: hero.ultColor,
        alpha: 1,
        vy: -36,
      });
    }
  }, [heroIdx]);

  useEffect(() => {
    const st = stateRef.current;
    st.pickup.elemIdx = activeElementIndex;
    const player = st.fighters[0];
    if (player) {
      player.elem = activeElementIndex;
      const el = ELEMENTAL_WEAPONS[activeElementIndex];
      st.floatingTexts.push({
        x: player.x,
        y: player.y - 34,
        text: `${el.emoji} ${el.name.toUpperCase()}`,
        color: el.primary,
        alpha: 1,
        vy: -36,
      });
    }
  }, [activeElementIndex]);

  const resetMatch = () => {
    const st = stateRef.current;
    st.fighters = makeInitialFighters(activeElementIndex, heroIdxRef.current);
    st.kos = 0;
    st.parries = 0;
    st.koCutIn = null;
    st.hazard = { phase: 'idle', timer: 5.5, y: 215, hitCd: 0 };
    st.shockwaves = [];
    st.sparks = [];
    st.floatingTexts = [{ x: 390, y: 150, text: '⚔️ BRAWL!', color: '#FFD166', alpha: 1, vy: -30 }];
    setHud({ hp: 10, rage: 45, kos: 0, parries: 0, koFlash: null });
  };

  useEffect(() => {
    const onKeyDown = (e) => {
      if (!playableRef.current) return;
      const tag = document.activeElement?.tagName;
      if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;
      const k = e.key.toLowerCase();
      const c = controlsRef.current;
      if (k === 'a' || k === 'arrowleft') c.left = true;
      if (k === 'd' || k === 'arrowright') c.right = true;
      if (k === 's' || k === 'arrowdown') c.drop = true;
      if (k === 'w' || k === 'arrowup' || k === ' ') {
        if (k === ' ' || k === 'arrowup') e.preventDefault();
        if (!e.repeat) c.jumpQueued = true;
      }
      if (k === 'j' || k === 'enter' || k === 'f') {
        if (!e.repeat) c.smashQueued = true;
      }
      if (k === 'shift' || k === 'k') {
        if (!e.repeat) c.dashQueued = true;
      }
      if (k === 'u' || k === 'e') {
        if (!e.repeat) c.ultQueued = true;
      }
    };

    const onKeyUp = (e) => {
      const k = e.key.toLowerCase();
      const c = controlsRef.current;
      if (k === 'a' || k === 'arrowleft') c.left = false;
      if (k === 'd' || k === 'arrowright') c.right = false;
      if (k === 's' || k === 'arrowdown') c.drop = false;
    };

    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    return () => {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('keyup', onKeyUp);
    };
  }, []);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    let raf = 0;
    let last = performance.now();
    let hudSyncAccum = 0;

    const bgImages = {};
    WORLDS.forEach((w) => {
      const img = new Image();
      img.src = w.image;
      bgImages[w.id] = img;
    });

    const platforms = [
      { x: 20, y: 368, w: 740, h: 24, solid: true },
      { x: 55, y: 274, w: 205, h: 16, solid: false },
      { x: 520, y: 274, w: 205, h: 16, solid: false },
      { x: 285, y: 215, w: 210, h: 14, solid: false },
      { x: 95, y: 138, w: 180, h: 14, solid: false },
      { x: 505, y: 138, w: 180, h: 14, solid: false },
      { x: 310, y: 82, w: 160, h: 14, solid: false },
    ];

    const jumpPads = [
      { x: 140, y: 358, w: 46 },
      { x: 594, y: 358, w: 46 },
    ];

    const sfx = (k) => { if (sfxRef.current) playSfxRef.current(k); };

    const spawnBurst = (x, y, color, label, count = 16, maxR = 84) => {
      const st = stateRef.current;
      st.shockwaves.push({ x, y, r: 10, maxR, color, alpha: 1 });
      if (label) {
        st.floatingTexts.push({ x, y: y - 18, text: label, color, alpha: 1, vy: -44 });
      }
      for (let i = 0; i < count; i++) {
        const a = (Math.PI * 2 * i) / count + Math.random() * 0.4;
        const sp = 85 + Math.random() * 230;
        st.sparks.push({ x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - 45, color, life: 0.4 + Math.random() * 0.35, maxLife: 0.75 });
      }
    };

    const applyHit = (attacker, victim, dmg, kbX, kbY, color, callout) => {
      const st = stateRef.current;
      if (victim.respawn > 0) return;

      // Perfect Dash-Parry check!
      if (attacker && victim.parryTimer > 0 && attacker.ultTimer <= 0) {
        victim.parryTimer = 0;
        victim.rage = Math.min(100, victim.rage + 25);
        attacker.stunTimer = 0.6;
        attacker.vx = -Math.sign(kbX || 1) * 260;
        attacker.vy = -190;
        if (victim.isPlayer) st.parries += 1;
        st.shake = 10;
        sfx('parry');
        spawnBurst((attacker.x + victim.x) * 0.5, victim.y, '#38BDF8', '🛡️ PERFECT PARRY!', 26, 105);
        return;
      }

      victim.hp = Math.max(0, victim.hp - dmg);
      victim.vx = kbX;
      victim.vy = kbY;
      victim.hitFlash = 0.22;
      if (attacker) {
        attacker.rage = Math.min(100, attacker.rage + 22);
        if (attacker.isPlayer) {
          st.combo += 1;
          st.comboTimer = 2.6;
          if (st.combo >= 3) {
            attacker.rage = Math.min(100, attacker.rage + 6);
            st.floatingTexts.push({ x: victim.x, y: victim.y - 34, text: st.combo >= 5 ? `⚡ ${st.combo}x UNSTOPPABLE!` : `🔥 ${st.combo}x COMBO!`, color: '#FFD166', alpha: 1, vy: -48 });
          }
        }
      }
      victim.rage = Math.min(100, victim.rage + 14);
      st.shake = Math.max(st.shake, dmg >= 3 ? 12 : 6);
      sfx(victim.hp <= 0 ? 'ko' : 'hit');
      spawnBurst((victim.x + (attacker?.x ?? victim.x)) * 0.5, victim.y, color, callout, dmg >= 3 ? 28 : 14, dmg >= 3 ? 130 : 78);

      if (victim.hp <= 0) {
        victim.respawn = 2.0;
        spawnBurst(victim.x, victim.y, '#FFD166', `💥 ${victim.name.toUpperCase()} K.O.!`, 28, 115);
        if (attacker?.isPlayer) {
          st.kos += 1;
          st.koCutIn = {
            striker: attacker.name,
            victim: victim.name,
            cry: `${attacker.hero?.cry || 'KAFU!'} — K.O.!`,
            portrait: attacker.portrait,
            timer: 1.5,
          };
        }
      }
    };

    const triggerSmash = (attacker) => {
      const st = stateRef.current;
      if (attacker.swingCd > 0 || attacker.respawn > 0 || attacker.stunTimer > 0) return;
      const elem = ELEMENTAL_WEAPONS[attacker.elem % ELEMENTAL_WEAPONS.length];
      attacker.swing = 0.34;
      attacker.swingCd = elem.id === 'lightning' ? 0.34 : 0.46;

      if (elem.id === 'lightning') attacker.vx += attacker.facing * 170;

      const reach = elem.id === 'water' ? 98 : elem.id === 'voidGold' ? 92 : 78;
      const dmg = attacker.isPlayer ? 2 : 1;
      const kbMult = elem.id === 'water' ? 1.55 : elem.id === 'voidGold' ? 1.35 : 1.05;

      let hitAnyone = false;
      for (const other of st.fighters) {
        if (other.id === attacker.id || other.respawn > 0) continue;
        const dx = other.x - attacker.x;
        const dy = other.y - attacker.y;
        const dist = Math.hypot(dx, dy);
        // Simultaneous Hammer Clash!
        if (dist < reach * 1.15 && other.swing > 0.12) {
          hitAnyone = true;
          const dir = dx >= 0 ? 1 : -1;
          attacker.vx = -dir * 220;
          other.vx = dir * 220;
          attacker.vy = -160;
          other.vy = -160;
          attacker.rage = Math.min(100, attacker.rage + 18);
          other.rage = Math.min(100, other.rage + 18);
          st.shake = 10;
          sfx('clash');
          spawnBurst((attacker.x + other.x) * 0.5, (attacker.y + other.y) * 0.5, '#FFD166', '⚔️ HAMMER CLASH!', 24, 105);
          break;
        }
        const inFront = elem.id === 'wind' || elem.id === 'voidGold' || dx * attacker.facing >= -18;
        if (dist < reach && inFront) {
          hitAnyone = true;
          const dir = dx >= 0 ? 1 : -1;
          applyHit(attacker, other, dmg, dir * 270 * kbMult, -230 * kbMult, elem.primary, `${elem.emoji} -${dmg}`);
          if (elem.id === 'fire') {
            for (const third of st.fighters) {
              if (third.id !== attacker.id && third.id !== other.id && third.respawn <= 0 && Math.hypot(third.x - other.x, third.y - other.y) < 105) {
                applyHit(attacker, third, 1, (third.x >= other.x ? 1 : -1) * 190, -170, '#FFB703', '🔥 BURN!');
              }
            }
          }
          if (elem.id === 'lightning') {
            for (const third of st.fighters) {
              if (third.id !== attacker.id && third.id !== other.id && third.respawn <= 0 && Math.hypot(third.x - other.x, third.y - other.y) < 135) {
                applyHit(attacker, third, 1, (third.x >= other.x ? 1 : -1) * 160, -150, '#00F5FF', '⚡ ZAP!');
                break;
              }
            }
          }
        }
      }
      if (!hitAnyone && attacker.isPlayer) {
        spawnBurst(attacker.x + attacker.facing * 32, attacker.y, elem.primary, null, 6, 42);
      }
    };

    const triggerUltimate = (attacker) => {
      const st = stateRef.current;
      if (attacker.rage < 100 || attacker.respawn > 0) return;
      const hero = attacker.hero || PLAYABLE_HEROES[0];
      attacker.rage = 0;
      attacker.ultTimer = 0.7;
      if (hero.region === 'Gulf' || hero.region === 'Horn') {
        attacker.vx = attacker.facing * 430;
        attacker.vy = -170;
      } else if (hero.region === 'Maghreb') {
        attacker.vy = 260;
      } else {
        attacker.vy = -210;
      }
      st.shake = 15;
      sfx('ult');
      spawnBurst(attacker.x, attacker.y, hero.ultColor, `${hero.ultEmoji} ${hero.ultName}!`, 38, 175);
      for (const other of st.fighters) {
        if (other.id === attacker.id || other.respawn > 0) continue;
        const dx = other.x - attacker.x;
        const dy = other.y - attacker.y;
        const radius = hero.region === 'Nile' || hero.region === 'Maghreb' ? 235 : 195;
        if (Math.hypot(dx, dy) < radius) {
          applyHit(attacker, other, 3, (dx >= 0 ? 1 : -1) * 390, -320, hero.ultColor, `${hero.ultEmoji} -3 ULT!`);
        }
      }
    };

    const handleMove = (e) => {
      const rect = canvas.getBoundingClientRect();
      stateRef.current.mouse = {
        x: (e.clientX - rect.left) / rect.width,
        y: (e.clientY - rect.top) / rect.height,
        inside: true,
      };
    };
    const handleLeave = () => { stateRef.current.mouse.inside = false; };
    const handleClick = (e) => {
      const rect = canvas.getBoundingClientRect();
      const cx = ((e.clientX - rect.left) / rect.width) * 780;
      const cy = ((e.clientY - rect.top) / rect.height) * 410;
      const st = stateRef.current;
      if (playableRef.current) {
        const player = st.fighters[0];
        if (player && player.respawn <= 0) {
          player.facing = cx >= player.x ? 1 : -1;
          triggerSmash(player);
        }
      } else {
        const elem = ELEMENTAL_WEAPONS[st.pickup.elemIdx];
        spawnBurst(cx, cy, elem.primary, `${elem.emoji} ${elem.name.toUpperCase()}!`, 22);
      }
    };

    canvas.addEventListener('mousemove', handleMove);
    canvas.addEventListener('mouseleave', handleLeave);
    canvas.addEventListener('click', handleClick);

    const tick = (now) => {
      const dt = Math.min(0.035, (now - last) / 1000);
      last = now;
      const t = now / 1000;
      const world = WORLDS[worldIndex] || WORLDS[0];
      const st = stateRef.current;
      const W = 780;
      const H = 410;

      if (st.shake > 0) st.shake = Math.max(0, st.shake - dt * 32);
      if (st.comboTimer > 0) {
        st.comboTimer = Math.max(0, st.comboTimer - dt);
        if (st.comboTimer <= 0) st.combo = 0;
      }
      if (st.portalCd > 0) st.portalCd = Math.max(0, st.portalCd - dt);
      if (st.koCutIn) {
        st.koCutIn.timer -= dt;
        if (st.koCutIn.timer <= 0) st.koCutIn = null;
      }

      // Stage Hazard Cycle
      const hz = st.hazard;
      hz.timer -= dt;
      if (hz.hitCd > 0) hz.hitCd -= dt;
      if (hz.phase === 'idle' && hz.timer <= 0) {
        hz.phase = 'warning';
        hz.timer = 1.5;
        hz.y = [138, 215, 274][Math.floor(Math.random() * 3)] - 12;
      } else if (hz.phase === 'warning' && hz.timer <= 0) {
        hz.phase = 'active';
        hz.timer = 2.4;
        st.shake = Math.max(st.shake, 7);
      } else if (hz.phase === 'active') {
        if (hz.hitCd <= 0) {
          for (const f of st.fighters) {
            if (f.respawn <= 0 && Math.abs(f.y - hz.y) < 30) {
              applyHit(null, f, 1, (f.x < W * 0.5 ? 1 : -1) * 240, -240, world.secondary, '⚠️ HAZARD!');
              hz.hitCd = 0.7;
            }
          }
        }
        if (hz.timer <= 0) { hz.phase = 'idle'; hz.timer = 6.5; }
      }

      const gravity = moonRef.current ? 460 : 880;

      for (let i = 0; i < st.fighters.length; i++) {
        const f = st.fighters[i];
        if (f.respawn > 0) {
          f.respawn -= dt;
          if (f.respawn <= 0) {
            f.hp = f.maxHp;
            f.x = 120 + Math.random() * 540;
            f.y = 60;
            f.vx = 0;
            f.vy = 0;
            spawnBurst(f.x, f.y, '#FFFFFF', `${f.flag} BACK!`, 10, 50);
          }
          continue;
        }

        if (f.swing > 0) f.swing = Math.max(0, f.swing - dt);
        if (f.swingCd > 0) f.swingCd = Math.max(0, f.swingCd - dt);
        if (f.dashCd > 0) f.dashCd = Math.max(0, f.dashCd - dt);
        if (f.parryTimer > 0) f.parryTimer = Math.max(0, f.parryTimer - dt);
        if (f.stunTimer > 0) f.stunTimer = Math.max(0, f.stunTimer - dt);
        if (f.ultTimer > 0) f.ultTimer = Math.max(0, f.ultTimer - dt);
        if (f.hitFlash > 0) f.hitFlash = Math.max(0, f.hitFlash - dt);
        if (f.dropTimer > 0) f.dropTimer = Math.max(0, f.dropTimer - dt);

        const elem = ELEMENTAL_WEAPONS[f.elem % ELEMENTAL_WEAPONS.length];
        const moveSpeed = elem.id === 'wind' ? 275 : 225;
        const jumpPower = elem.id === 'wind' ? -455 : -410;
        const maxJumps = elem.id === 'wind' ? 3 : 2;

        if (f.isPlayer && playableRef.current && f.stunTimer <= 0) {
          const c = controlsRef.current;
          const dir = (c.right ? 1 : 0) - (c.left ? 1 : 0);
          if (dir !== 0) {
            f.facing = dir;
            f.vx += (dir * moveSpeed - f.vx) * Math.min(1, dt * 13);
          } else {
            f.vx *= Math.pow(0.001, dt);
          }
          if (c.drop) f.dropTimer = 0.22;
          if (c.jumpQueued) {
            c.jumpQueued = false;
            if (f.jumpsLeft > 0) {
              f.vy = jumpPower;
              f.jumpsLeft -= 1;
              f.grounded = false;
              sfx('jump');
              spawnBurst(f.x, f.y + 14, '#FFFFFF', null, 5, 28);
            }
          }
          if (c.dashQueued) {
            c.dashQueued = false;
            if (f.dashCd <= 0) {
              f.dashCd = 0.7;
              f.parryTimer = 0.22; // Generous browser Dash-Parry window!
              f.vx = f.facing * 500;
              f.vy = Math.min(f.vy, -60);
              spawnBurst(f.x, f.y, '#38BDF8', '🛡️ DASH!', 8, 42);
            }
          }
          if (c.smashQueued) { c.smashQueued = false; triggerSmash(f); }
          if (c.ultQueued) { c.ultQueued = false; triggerUltimate(f); }
        } else if (f.stunTimer <= 0) {
          const aliveTargets = st.fighters.filter((o) => o.id !== f.id && o.respawn <= 0);
          const target = aliveTargets.sort((a, b) => Math.hypot(a.x - f.x, a.y - f.y) - Math.hypot(b.x - f.x, b.y - f.y))[0];
          if (target) {
            const dx = target.x - f.x;
            const dy = target.y - f.y;
            const desiredDir = dx > 24 ? 1 : dx < -24 ? -1 : f.facing;
            f.vx += (desiredDir * 140 - f.vx) * Math.min(1, dt * 3.6);
            f.facing = f.vx >= 0 ? 1 : -1;
            if (dy < -55 && f.grounded && Math.random() < 0.04) { f.vy = -410; f.grounded = false; }
            else if (dy > 65 && f.grounded && Math.random() < 0.03) { f.dropTimer = 0.25; }
            if (Math.hypot(dx, dy) < 74 && f.swingCd <= 0 && Math.random() < 0.09) triggerSmash(f);
          }
        }

        f.vy += gravity * dt;
        const prevY = f.y;
        f.x += f.vx * dt;
        f.y += f.vy * dt;
        f.grounded = false;

        if (f.x < 40) { f.x = 40; f.vx = Math.abs(f.vx) * 0.4; }
        if (f.x > W - 40) { f.x = W - 40; f.vx = -Math.abs(f.vx) * 0.4; }

        for (const p of platforms) {
          if (!p.solid && f.dropTimer > 0) continue;
          if (f.vy >= 0 && f.x > p.x - 10 && f.x < p.x + p.w + 10 && prevY <= p.y - 16 && f.y >= p.y - 18) {
            f.y = p.y - 18;
            f.vy = 0;
            f.grounded = true;
            f.jumpsLeft = maxJumps;
          }
        }

        for (const pad of jumpPads) {
          if (Math.abs(f.x - (pad.x + pad.w * 0.5)) < 28 && Math.abs(f.y - (pad.y - 12)) < 24 && f.vy >= -40) {
            f.vy = -530;
            f.jumpsLeft = maxJumps;
            spawnBurst(pad.x + pad.w * 0.5, pad.y, world.accent, null, 8, 44);
          }
        }

        // Interactive Neon Warp Portals (World 0) in browser Mini-Brawl!
        if (world.id === 'neon' && f.isPlayer && st.portalCd <= 0) {
          if (Math.hypot(f.x - 100, f.y - 110) < 26) {
            f.x = 670; f.y = 110; st.portalCd = 1.6;
            sfx('parry');
            spawnBurst(670, 110, '#FF2A85', '🌀 WARP!', 16, 72);
          } else if (Math.hypot(f.x - 670, f.y - 110) < 26) {
            f.x = 100; f.y = 110; st.portalCd = 1.6;
            sfx('parry');
            spawnBurst(100, 110, '#00F5FF', '🌀 WARP!', 16, 72);
          }
        }

        if (st.pickup.cooldown <= 0 && Math.hypot(f.x - st.pickup.x, f.y - st.pickup.y) < 34) {
          f.elem = st.pickup.elemIdx;
          f.rage = Math.min(100, f.rage + 25);
          st.pickup.cooldown = 4.5;
          const el = ELEMENTAL_WEAPONS[st.pickup.elemIdx];
          spawnBurst(st.pickup.x, st.pickup.y, el.primary, `${el.emoji} EQUIPPED!`, 18, 86);
        }
      }

      if (st.pickup.cooldown > 0) st.pickup.cooldown = Math.max(0, st.pickup.cooldown - dt);

      hudSyncAccum += dt;
      if (hudSyncAccum >= 0.08) {
        hudSyncAccum = 0;
        const player = st.fighters[0];
        setHud({
          hp: player ? player.hp : 0,
          rage: player ? Math.round(player.rage) : 0,
          kos: st.kos,
          parries: st.parries,
          combo: st.combo,
          koFlash: st.koCutIn ? { ...st.koCutIn } : null,
        });
      }

      // ===== RENDER =====
      ctx.save();
      if (st.shake > 0) ctx.translate((Math.random() - 0.5) * st.shake, (Math.random() - 0.5) * st.shake);

      const bg = bgImages[world.id];
      const px = st.mouse.inside ? (st.mouse.x - 0.5) * -18 : Math.sin(t * 0.4) * 6;
      const py = st.mouse.inside ? (st.mouse.y - 0.5) * -10 : Math.cos(t * 0.3) * 4;

      const skyGrad = ctx.createLinearGradient(0, 0, 0, H);
      skyGrad.addColorStop(0, world.sky[0]);
      skyGrad.addColorStop(1, world.sky[1]);
      ctx.fillStyle = skyGrad;
      ctx.fillRect(0, 0, W, H);

      if (bg && bg.complete && bg.naturalWidth > 0) {
        ctx.save();
        ctx.globalAlpha = 0.72;
        ctx.drawImage(bg, -24 + px, -16 + py, W + 48, H + 32);
        ctx.restore();
      }

      const vig = ctx.createLinearGradient(0, 0, 0, H);
      vig.addColorStop(0, 'rgba(8,10,18,0.22)');
      vig.addColorStop(1, 'rgba(8,10,18,0.65)');
      ctx.fillStyle = vig;
      ctx.fillRect(0, 0, W, H);

      // Choke shrine
      ctx.save();
      ctx.fillStyle = `${world.accent}18`;
      ctx.strokeStyle = `${world.accent}44`;
      ctx.lineWidth = 1;
      ctx.fillRect(285, 165, 210, 50);
      ctx.strokeRect(285, 165, 210, 50);
      ctx.font = '800 10px Outfit, sans-serif';
      ctx.fillStyle = `${world.accent}bb`;
      ctx.textAlign = 'center';
      ctx.fillText(moonRef.current ? '🌙 MOON GRAVITY • ELEMENTAL SHRINE' : 'CHOKE POINT • ELEMENTAL SHRINE', 390, 180);
      ctx.restore();

      for (const p of platforms) {
        ctx.save();
        ctx.fillStyle = p.solid ? world.plat : `${world.accent}35`;
        ctx.strokeStyle = p.solid ? world.trim : world.secondary;
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.roundRect(p.x, p.y, p.w, p.h, 5);
        ctx.fill();
        ctx.stroke();
        ctx.restore();
      }

      for (const pad of jumpPads) {
        ctx.save();
        ctx.fillStyle = world.secondary;
        ctx.shadowColor = world.accent;
        ctx.shadowBlur = 14;
        ctx.beginPath();
        ctx.roundRect(pad.x, pad.y, pad.w, 10, 4);
        ctx.fill();
        ctx.restore();
      }

      // World Toy visual in Neon Cybergrid: Linked Cyan <-> Magenta Warp Portals!
      if (world.id === 'neon') {
        for (const [pxp, pyp, col] of [[100, 110, '#00F5FF'], [670, 110, '#FF2A85']]) {
          ctx.save();
          ctx.beginPath();
          ctx.ellipse(pxp, pyp, 14, 22, 0, 0, Math.PI * 2);
          ctx.fillStyle = `${col}33`;
          ctx.strokeStyle = col;
          ctx.lineWidth = 2.6;
          ctx.shadowColor = col;
          ctx.shadowBlur = 16;
          ctx.fill();
          ctx.stroke();
          ctx.font = '800 8px Outfit, sans-serif';
          ctx.fillStyle = col;
          ctx.textAlign = 'center';
          ctx.fillText('🌀 WARP', pxp, pyp - 26);
          ctx.restore();
        }
      }

      if (hz.phase === 'warning') {
        const pulse = 0.35 + 0.35 * Math.sin(t * 22);
        ctx.save();
        ctx.fillStyle = `rgba(255, 77, 109, ${pulse * 0.45})`;
        ctx.fillRect(20, hz.y - 16, W - 40, 32);
        ctx.strokeStyle = '#FF4D6D';
        ctx.setLineDash([10, 8]);
        ctx.lineWidth = 2;
        ctx.strokeRect(20, hz.y - 16, W - 40, 32);
        ctx.font = '900 11px Outfit, sans-serif';
        ctx.fillStyle = '#FFE066';
        ctx.textAlign = 'center';
        ctx.fillText(`⚠️ ${world.hazard.toUpperCase()} INCOMING`, W / 2, hz.y + 4);
        ctx.restore();
      } else if (hz.phase === 'active') {
        ctx.save();
        const beamG = ctx.createLinearGradient(0, hz.y - 18, 0, hz.y + 18);
        beamG.addColorStop(0, `${world.secondary}22`);
        beamG.addColorStop(0.5, world.secondary);
        beamG.addColorStop(1, `${world.secondary}22`);
        ctx.fillStyle = beamG;
        ctx.shadowColor = world.secondary;
        ctx.shadowBlur = 22;
        ctx.fillRect(20, hz.y - 16, W - 40, 32);
        ctx.fillStyle = '#FFFFFF';
        ctx.fillRect(20, hz.y - 3, W - 40, 6);
        ctx.restore();
      }

      if (st.pickup.cooldown <= 0) {
        const elem = ELEMENTAL_WEAPONS[st.pickup.elemIdx];
        const bobY = Math.sin(t * 3.8) * 6;
        ctx.save();
        ctx.translate(st.pickup.x, st.pickup.y + bobY);
        ctx.beginPath();
        ctx.arc(0, 0, 19 + Math.sin(t * 6) * 2, 0, Math.PI * 2);
        ctx.fillStyle = `${elem.primary}30`;
        ctx.strokeStyle = elem.primary;
        ctx.lineWidth = 2.4;
        ctx.shadowColor = elem.primary;
        ctx.shadowBlur = 16;
        ctx.fill();
        ctx.stroke();
        ctx.font = '17px sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.fillText(elem.emoji, 0, 1);
        ctx.restore();
      }

      for (const f of st.fighters) {
        if (f.respawn > 0) continue;
        const fElem = ELEMENTAL_WEAPONS[f.elem % ELEMENTAL_WEAPONS.length];
        ctx.save();
        ctx.translate(f.x, f.y);

        // Perfect Dash-Parry Cyan Shield Aura
        if (f.parryTimer > 0) {
          ctx.beginPath();
          ctx.arc(0, 0, 29, 0, Math.PI * 2);
          ctx.fillStyle = 'rgba(56, 189, 248, 0.22)';
          ctx.strokeStyle = '#38BDF8';
          ctx.lineWidth = 2.6;
          ctx.shadowColor = '#38BDF8';
          ctx.shadowBlur = 16;
          ctx.stroke();
          ctx.fill();
        }

        // 100% Rage Aura
        if (f.rage >= 100 || f.ultTimer > 0) {
          const auraColor = f.hero?.ultColor || '#FFD166';
          ctx.beginPath();
          ctx.arc(0, 0, 26 + Math.sin(t * 14) * 3, 0, Math.PI * 2);
          ctx.strokeStyle = auraColor;
          ctx.lineWidth = 3;
          ctx.shadowColor = auraColor;
          ctx.shadowBlur = 18;
          ctx.stroke();
        }

        if (f.isPlayer && playableRef.current) {
          ctx.fillStyle = '#FFD166';
          ctx.beginPath();
          ctx.moveTo(0, -49);
          ctx.lineTo(-6, -57);
          ctx.lineTo(6, -57);
          ctx.closePath();
          ctx.fill();
        }

        // Flowing dynamic cloth cape ribbon behind fighter
        ctx.fillStyle = f.head;
        ctx.beginPath();
        ctx.moveTo(-f.facing * 6, -4);
        ctx.quadraticCurveTo(-f.facing * 20 - f.vx * 0.03, 6 + Math.sin(t * 12 + f.x * 0.04) * 3, -f.facing * 18 - f.vx * 0.04, 15);
        ctx.lineTo(-f.facing * 6, 14);
        ctx.closePath();
        ctx.fill();

        ctx.fillStyle = 'rgba(0,0,0,0.45)';
        ctx.beginPath();
        ctx.ellipse(0, 19, 15, 4, 0, 0, Math.PI * 2);
        ctx.fill();

        ctx.fillStyle = f.hitFlash > 0 ? '#FFFFFF' : f.robe;
        ctx.strokeStyle = f.trim;
        ctx.lineWidth = 1.8;
        ctx.beginPath();
        ctx.roundRect(-12, -4, 24, 21, 6);
        ctx.fill();
        ctx.stroke();

        ctx.fillStyle = '#D5A07A';
        ctx.beginPath();
        ctx.arc(0, -11, 8.5, 0, Math.PI * 2);
        ctx.fill();

        // Expressive eyes (glowing gold at 100% Rage, X-eyes when stunned)
        if (f.stunTimer > 0) {
          ctx.font = '900 9px sans-serif';
          ctx.fillStyle = '#111';
          ctx.textAlign = 'center';
          ctx.fillText('× ×', f.facing * 2, -9);
        } else {
          ctx.fillStyle = f.rage >= 100 ? '#FFD166' : '#111827';
          ctx.beginPath();
          ctx.arc(f.facing * 2 - 2.4, -11.5, 1.5, 0, Math.PI * 2);
          ctx.arc(f.facing * 2 + 2.4, -11.5, 1.5, 0, Math.PI * 2);
          ctx.fill();
        }

        ctx.fillStyle = f.head;
        ctx.beginPath();
        ctx.roundRect(-10, -22, 20, 8, 4);
        ctx.fill();

        const swingProg = f.swing > 0 ? 1 - f.swing / 0.34 : 0;
        const angle = f.swing > 0
          ? (f.facing > 0 ? -1.4 + swingProg * 2.7 : Math.PI + 1.4 - swingProg * 2.7)
          : (f.facing > 0 ? -0.45 : Math.PI + 0.45);

        if (f.swing > 0.05) {
          ctx.save();
          ctx.beginPath();
          ctx.arc(0, 0, 48, angle - 0.6, angle + 0.6);
          ctx.strokeStyle = fElem.primary;
          ctx.lineWidth = 8;
          ctx.shadowColor = fElem.primary;
          ctx.shadowBlur = 18;
          ctx.stroke();
          ctx.restore();
        }

        ctx.save();
        ctx.rotate(angle);
        ctx.fillStyle = '#78350F';
        ctx.fillRect(6, -2.5, 28, 5);
        ctx.fillStyle = f.swing > 0 ? fElem.primary : f.hammer;
        ctx.strokeStyle = f.trim;
        ctx.lineWidth = 1.8;
        ctx.beginPath();
        ctx.roundRect(28, -11, 14, 22, 4);
        ctx.fill();
        ctx.stroke();
        ctx.restore();

        const hpRatio = f.hp / f.maxHp;
        ctx.fillStyle = 'rgba(0,0,0,0.65)';
        ctx.fillRect(-18, -32, 36, 4.5);
        ctx.fillStyle = hpRatio > 0.4 ? '#34D399' : '#FF4D6D';
        ctx.fillRect(-18, -32, 36 * hpRatio, 4.5);

        ctx.font = '800 9.5px Outfit, sans-serif';
        ctx.fillStyle = f.isPlayer ? '#FFD166' : '#FFFFFF';
        ctx.textAlign = 'center';
        ctx.fillText(`${f.flag} ${f.name}`, 0, -37);
        ctx.restore();
      }

      for (let i = st.shockwaves.length - 1; i >= 0; i--) {
        const sw = st.shockwaves[i];
        sw.r += (sw.maxR - sw.r) * Math.min(1, dt * 11);
        sw.alpha -= dt * 2.5;
        if (sw.alpha <= 0) { st.shockwaves.splice(i, 1); continue; }
        ctx.save();
        ctx.beginPath();
        ctx.arc(sw.x, sw.y, sw.r, 0, Math.PI * 2);
        ctx.strokeStyle = sw.color;
        ctx.globalAlpha = sw.alpha;
        ctx.lineWidth = 3.5;
        ctx.shadowColor = sw.color;
        ctx.shadowBlur = 14;
        ctx.stroke();
        ctx.restore();
      }

      for (let i = st.sparks.length - 1; i >= 0; i--) {
        const sp = st.sparks[i];
        sp.x += sp.vx * dt;
        sp.y += sp.vy * dt;
        sp.vy += 320 * dt;
        sp.life -= dt;
        if (sp.life <= 0) { st.sparks.splice(i, 1); continue; }
        ctx.save();
        ctx.globalAlpha = sp.life / sp.maxLife;
        ctx.fillStyle = sp.color;
        ctx.beginPath();
        ctx.arc(sp.x, sp.y, 2.8, 0, Math.PI * 2);
        ctx.fill();
        ctx.restore();
      }

      for (let i = st.floatingTexts.length - 1; i >= 0; i--) {
        const ft = st.floatingTexts[i];
        ft.y += ft.vy * dt;
        ft.alpha -= dt * 1.3;
        if (ft.alpha <= 0) { st.floatingTexts.splice(i, 1); continue; }
        ctx.save();
        ctx.globalAlpha = ft.alpha;
        ctx.font = '900 13px Outfit, sans-serif';
        ctx.fillStyle = ft.color;
        ctx.textAlign = 'center';
        ctx.shadowColor = '#000';
        ctx.shadowBlur = 8;
        ctx.fillText(ft.text, ft.x, ft.y);
        ctx.restore();
      }

      ctx.restore();
      raf = requestAnimationFrame(tick);
    };

    raf = requestAnimationFrame(tick);
    return () => {
      cancelAnimationFrame(raf);
      canvas.removeEventListener('mousemove', handleMove);
      canvas.removeEventListener('mouseleave', handleLeave);
      canvas.removeEventListener('click', handleClick);
    };
  }, [worldIndex]);

  const activeHero = PLAYABLE_HEROES[heroIdx] || PLAYABLE_HEROES[0];

  const holdBtn = (key) => ({
    onMouseDown: () => { controlsRef.current[key] = true; },
    onMouseUp: () => { controlsRef.current[key] = false; },
    onMouseLeave: () => { controlsRef.current[key] = false; },
    onTouchStart: (e) => { e.preventDefault(); controlsRef.current[key] = true; },
    onTouchEnd: () => { controlsRef.current[key] = false; },
  });

  const tapBtn = (key) => ({
    onClick: () => { controlsRef.current[key] = true; },
    onTouchStart: (e) => { e.preventDefault(); controlsRef.current[key] = true; },
  });

  return (
    <div className="mini-brawl-wrap">
      {/* Live Mini-Brawl Top HUD */}
      <div className="mini-hud">
        <div className="mini-hud-stat">
          <span className="mini-hud-label">{activeHero.flag} {activeHero.name.toUpperCase()}</span>
          <div className="mini-bar"><div className="mini-bar-hp" style={{ width: `${(hud.hp / 10) * 100}%` }} /></div>
          <span className="mini-hud-val">{hud.hp}/10</span>
        </div>
        <div className="mini-hud-stat">
          <span className="mini-hud-label">{activeHero.ultEmoji} RAGE</span>
          <div className="mini-bar"><div className={`mini-bar-rage ${hud.rage >= 100 ? 'ready' : ''}`} style={{ width: `${hud.rage}%` }} /></div>
          <span className="mini-hud-val">{hud.rage}%</span>
        </div>
        <div className="mini-hud-kos">💀 {hud.kos} • 🛡️ {hud.parries}{hud.combo >= 2 ? ` • 🔥 ${hud.combo}x` : ''}</div>
        <div className="mini-hud-mode">
          <button type="button" className={`world-tab ${moonGravity ? 'active' : ''}`} onClick={() => setMoonGravity((v) => !v)} title="Toggle Moon Gravity">🌙</button>
          <button type="button" className={`world-tab ${sfxEnabled ? 'active' : ''}`} onClick={() => setSfxEnabled((v) => !v)} title="Toggle Web Audio SFX">{sfxEnabled ? '🔊' : '🔇'}</button>
          <button type="button" className={`world-tab ${playableMode ? 'active' : ''}`} onClick={() => setPlayableMode((v) => !v)}>
            {playableMode ? '🎮 Play' : '🤖 Auto'}
          </button>
          <button type="button" className="world-tab" onClick={resetMatch} title="Reset">🔄</button>
        </div>
      </div>

      {/* 5 Regional Hero Switcher Bar */}
      <div className="hero-switcher-bar">
        {PLAYABLE_HEROES.map((h, i) => (
          <button
            key={h.id}
            type="button"
            className={`world-tab ${heroIdx === i ? 'active' : ''}`}
            onClick={() => setHeroIdx(i)}
            title={`${h.name} — ${h.ultName}`}
          >
            {h.flag} {h.name} {h.ultEmoji}
          </button>
        ))}
      </div>

      {/* Canvas + 3D Portrait K.O. Cut-In Overlay */}
      <div className="canvas-stage-box">
        <canvas ref={canvasRef} width={780} height={410} className="arena-canvas" />
        {hud.koFlash && (
          <div className="ko-cutin-banner">
            <img src={hud.koFlash.portrait} alt={hud.koFlash.striker} />
            <div>
              <div className="ko-cutin-tag">⚡ {hud.koFlash.cry}</div>
              <div className="ko-cutin-sub">{hud.koFlash.striker} knocked out {hud.koFlash.victim}!</div>
            </div>
          </div>
        )}
      </div>

      {/* Playable On-Screen Controls */}
      {playableMode && (
        <div className="mini-controls">
          <div className="mini-controls-group">
            <button type="button" className="pad-btn" {...holdBtn('left')}>◀</button>
            <button type="button" className="pad-btn" {...holdBtn('drop')}>⬇</button>
            <button type="button" className="pad-btn" {...holdBtn('right')}>▶</button>
          </div>
          <div className="mini-controls-group">
            <button type="button" className="pad-btn pad-jump" {...tapBtn('jumpQueued')}>⬆ JUMP</button>
            <button type="button" className="pad-btn pad-dash" {...tapBtn('dashQueued')}>🛡️ PARRY</button>
            <button type="button" className="pad-btn pad-smash" {...tapBtn('smashQueued')}>🔨 SMASH</button>
            {hud.rage >= 100 && (
              <button type="button" className="pad-btn pad-ult" {...tapBtn('ultQueued')}>
                {activeHero.ultEmoji} {activeHero.ultName.split(' ')[0]}!
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}

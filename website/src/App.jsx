import React, { useEffect, useState } from 'react';
import ArenaPreviewCanvas from './ArenaPreviewCanvas';
import {
  APP_VERSION,
  COPY,
  ELEMENTAL_WEAPONS,
  FIGHTERS,
  LANGUAGES,
  REGIONAL_ULTIMATES,
  V020_HIGHLIGHTS,
  WORLDS,
} from './data';

function TiltCard({ className = '', style = {}, children, onClick }) {
  const [tilt, setTilt] = useState({ rx: 0, ry: 0 });

  const onMove = (e) => {
    const r = e.currentTarget.getBoundingClientRect();
    const px = (e.clientX - r.left) / r.width - 0.5;
    const py = (e.clientY - r.top) / r.height - 0.5;
    setTilt({ rx: -py * 8, ry: px * 10 });
  };

  return (
    <div
      className={`tilt-card ${className}`}
      style={{
        ...style,
        transform: `perspective(900px) rotateX(${tilt.rx}deg) rotateY(${tilt.ry}deg)`,
      }}
      onMouseMove={onMove}
      onMouseLeave={() => setTilt({ rx: 0, ry: 0 })}
      onClick={onClick}
    >
      {children}
    </div>
  );
}

export default function App() {
  const [lang, setLang] = useState('en');
  const resolveRoute = () => {
    const p = window.location.pathname.replace(/^\/+|\/+$/g, '').toLowerCase();
    if (p === 'support' || p === 'privacy') return p;
    const h = window.location.hash.replace('#', '').toLowerCase();
    return h === 'support' || h === 'privacy' ? h : 'home';
  };
  const [route, setRoute] = useState(resolveRoute);
  const [worldIdx, setWorldIdx] = useState(0);
  const [elemIdx, setElemIdx] = useState(0);
  const [regionFilter, setRegionFilter] = useState('All');
  const [mousePos, setMousePos] = useState({ x: 400, y: 240 });

  const langMeta = LANGUAGES.find((l) => l.id === lang) || LANGUAGES[0];
  const copy = COPY[lang] || COPY.en;
  const activeElem = ELEMENTAL_WEAPONS[elemIdx];

  useEffect(() => {
    document.documentElement.dir = langMeta.rtl ? 'rtl' : 'ltr';
    document.documentElement.lang = langMeta.id;
  }, [langMeta]);

  useEffect(() => {
    document.documentElement.style.setProperty('--accent', activeElem.primary);
    document.documentElement.style.setProperty('--accent-secondary', activeElem.secondary);
  }, [activeElem]);

  useEffect(() => {
    const onMove = (e) => setMousePos({ x: e.clientX, y: e.clientY });
    const onRouteChange = () => setRoute(resolveRoute());
    window.addEventListener('mousemove', onMove, { passive: true });
    window.addEventListener('hashchange', onRouteChange);
    window.addEventListener('popstate', onRouteChange);
    return () => {
      window.removeEventListener('mousemove', onMove);
      window.removeEventListener('hashchange', onRouteChange);
      window.removeEventListener('popstate', onRouteChange);
    };
  }, []);

  const navigate = (nextRoute, sectionId) => {
    setRoute(nextRoute);
    if (nextRoute === 'support' || nextRoute === 'privacy') {
      window.history.pushState({}, '', `/${nextRoute}`);
    } else {
      window.history.pushState({}, '', sectionId ? `/#${sectionId}` : '/');
    }
    if (nextRoute === 'home' && sectionId) {
      setTimeout(() => {
        document.getElementById(sectionId)?.scrollIntoView({ behavior: 'smooth' });
      }, 40);
    } else {
      window.scrollTo({ top: 0, behavior: 'smooth' });
    }
  };

  const regions = ['All', 'Gulf', 'Levant', 'Nile', 'Maghreb', 'Horn'];
  const visibleFighters = regionFilter === 'All'
    ? FIGHTERS
    : FIGHTERS.filter((f) => f.region === regionFilter);

  return (
    <>
      <div className="cursor-aura" style={{ left: mousePos.x, top: mousePos.y }} />

      <div className="page-shell">
        <header className="navbar">
          <div className="nav-inner">
            <a href="#top" className="brand" onClick={(e) => { e.preventDefault(); navigate('home'); }}>
              <img src="/assets/app-icon.png" alt="Hammer Brawl" />
              <span className="brand-title">{copy.heroTitle}</span>
              <span className="brand-ver">v{APP_VERSION}</span>
            </a>

            <nav className="nav-links">
              <button className={`nav-link-btn ${route === 'home' ? 'active' : ''}`} onClick={() => navigate('home', 'arena')}>
                {copy.navArena}
              </button>
              <button className="nav-link-btn" onClick={() => navigate('home', 'ultimates')}>
                {copy.navUltimates}
              </button>
              <button className="nav-link-btn" onClick={() => navigate('home', 'elements')}>
                {copy.navElements}
              </button>
              <button className="nav-link-btn" onClick={() => navigate('home', 'fighters')}>
                {copy.navFighters}
              </button>
              <button className="nav-link-btn" onClick={() => navigate('home', 'worlds')}>
                {copy.navWorlds}
              </button>
              <button className={`nav-link-btn ${route === 'support' ? 'active' : ''}`} onClick={() => navigate('support')}>
                {copy.navSupport}
              </button>
              <button className={`nav-link-btn ${route === 'privacy' ? 'active' : ''}`} onClick={() => navigate('privacy')}>
                {copy.navPrivacy}
              </button>

              <select
                id="language-select"
                name="language"
                className="lang-select"
                aria-label="Language"
                value={lang}
                onChange={(e) => setLang(e.target.value)}
              >
                {LANGUAGES.map((l) => (
                  <option key={l.id} value={l.id}>
                    {l.flag} {l.label}
                  </option>
                ))}
              </select>
            </nav>
          </div>
        </header>

        {route === 'support' && (
          <main className="section">
            <div className="legal-card">
              <h2>Hammer Brawl — Support</h2>
              <p>
                Need help with <strong>Hammer Brawl (v{APP_VERSION})</strong> on iPhone, iPad, or Apple Silicon Mac?
                We’re happy to help with Game Center multiplayer, Invite Codes, local Wi-Fi/Bluetooth rooms, Regional Ultimates, or controller setup.
              </p>
              <h3>Contact Support</h3>
              <p>
                Developer: <strong>Mohamed Tagelsir Elgeili Babiker (Momin Abdelrahman)</strong><br />
                Email: <a href="mailto:mohamedtag13@gmail.com">mohamedtag13@gmail.com</a>
              </p>
              <h3>Quick Troubleshooting</h3>
              <p>
                • <strong>Online Game Center &amp; Invite Codes:</strong> Make sure Game Center is signed in under iOS Settings → Game Center.<br />
                • <strong>Local Nearby Multiplayer:</strong> Allow Local Network access when prompted so nearby iPhones and iPads can discover your arena.<br />
                • <strong>Touch &amp; Controller Controls:</strong> Move Left/Right and Drop Down with the Left Joystick. Tap JUMP (tap again mid-air to double-jump), SMASH (hold to charge), and DASH on the right — plus the glowing ULT button when Rage hits 100%! PlayStation, Xbox &amp; MFi controllers work automatically (L2 for Ultimate).
              </p>
            </div>
          </main>
        )}

        {route === 'privacy' && (
          <main className="section">
            <div className="legal-card">
              <h2>Hammer Brawl — Privacy Policy</h2>
              <p><em>Effective Date: December 12, 2026 • App Version {APP_VERSION}</em></p>
              <p>
                <strong>Data Not Collected:</strong> Hammer Brawl does not collect, store, sell, or share any personal data,
                analytics, advertising identifiers, or location data on developer servers.
              </p>
              <h3>Apple Game Center</h3>
              <p>
                Optional online matchmaking, Invite Code rooms, Friends online status, achievements, and the <em>Match Wins</em> leaderboard
                are provided directly by Apple’s Game Center framework and governed by Apple’s Privacy Policy.
              </p>
              <h3>Local Network (Wi-Fi &amp; Bluetooth)</h3>
              <p>
                Nearby multiplayer uses Apple’s Multipeer Connectivity framework to exchange ephemeral real-time gameplay inputs
                only between nearby devices in the same match. No network data is logged or stored after a match ends.
              </p>
              <h3>Contact</h3>
              <p>
                Questions about privacy? Email <a href="mailto:mohamedtag13@gmail.com">mohamedtag13@gmail.com</a>.
              </p>
            </div>
          </main>
        )}

        {route === 'home' && (
          <main id="top">
            {/* Hero + Full Playable Browser Mini-Brawl */}
            <section className="hero" id="arena">
              <div>
                <div className="hero-badge">⚔️ {copy.badge}</div>
                <h1 className="hero-h1">{copy.heroTitle}</h1>
                <p className="hero-sub">{copy.heroSub}</p>

                <div className="hero-pills">
                  <span className="pill">🦅 5 Regional Ultimates</span>
                  <span className="pill">⚠️ Stage Hazards</span>
                  <span className="pill">👥 Up to 9P &amp; 3 Teams</span>
                  <span className="pill">🎮 Touch + PS/Xbox Controllers</span>
                </div>

                <div className="hero-actions">
                  <a href="#play-stage" className="btn-primary">🎮 {copy.ctaPrimary}</a>
                  <a href="#ultimates" className="btn-secondary">🦅 {copy.ctaSecondary}</a>
                </div>
              </div>

              <div className="stage-frame" id="play-stage">
                <ArenaPreviewCanvas worldIndex={worldIdx} activeElementIndex={elemIdx} />
                <div className="stage-bar">
                  <div className="world-tabs">
                    {WORLDS.map((w, i) => (
                      <button
                        key={w.id}
                        type="button"
                        className={`world-tab ${worldIdx === i ? 'active' : ''}`}
                        onClick={() => setWorldIdx(i)}
                      >
                        {w.name.split(' ')[0]}
                      </button>
                    ))}
                  </div>
                  <div className="world-tabs">
                    {ELEMENTAL_WEAPONS.map((el, i) => (
                      <button
                        key={el.id}
                        type="button"
                        className={`world-tab ${elemIdx === i ? 'active' : ''}`}
                        onClick={() => setElemIdx(i)}
                        title={`Equip ${el.name}`}
                      >
                        {el.emoji}
                      </button>
                    ))}
                  </div>
                </div>
                <p className="stage-hint">✨ {copy.previewHint}</p>
              </div>
            </section>

            {/* What's New in v0.20 Highlights */}
            <section className="section" id="whats-new">
              <div className="section-header">
                <h2 className="section-title">{copy.whatsNewTitle}</h2>
                <p className="section-sub">{copy.whatsNewSub}</p>
              </div>
              <div className="highlights-grid">
                {V020_HIGHLIGHTS.map((item) => (
                  <TiltCard
                    key={item.title}
                    className="highlight-card"
                    style={{ '--hl-color': item.color }}
                  >
                    <div className="highlight-icon">{item.icon}</div>
                    <h3>{item.title}</h3>
                    <p>{item.desc}</p>
                  </TiltCard>
                ))}
              </div>
            </section>

            {/* 5 Regional Hero Ultimates */}
            <section className="section" id="ultimates">
              <div className="section-header">
                <h2 className="section-title">{copy.ultimatesTitle}</h2>
                <p className="section-sub">{copy.ultimatesSub}</p>
              </div>
              <div className="elements-grid">
                {REGIONAL_ULTIMATES.map((u) => (
                  <TiltCard
                    key={u.id}
                    className="element-card"
                    style={{ '--el-primary': u.color, '--el-secondary': u.secondary }}
                  >
                    <div className="element-orb">{u.emoji}</div>
                    <div className="element-name">{lang === 'ar' ? u.arName : u.name}</div>
                    <span className="element-ability">{u.region.toUpperCase()} • 3 DMG</span>
                    <p className="element-desc">{u.desc}</p>
                    <div className="ult-heroes">{u.heroes}</div>
                  </TiltCard>
                ))}
              </div>
            </section>

            {/* 5 Elemental Weapons Showcase */}
            <section className="section" id="elements">
              <div className="section-header">
                <h2 className="section-title">{copy.elementsTitle}</h2>
                <p className="section-sub">{copy.elementsSub}</p>
              </div>
              <div className="elements-grid">
                {ELEMENTAL_WEAPONS.map((el, i) => (
                  <TiltCard
                    key={el.id}
                    className={`element-card ${elemIdx === i ? 'active' : ''}`}
                    style={{ '--el-primary': el.primary, '--el-secondary': el.secondary }}
                    onClick={() => {
                      setElemIdx(i);
                      navigate('home', 'play-stage');
                    }}
                  >
                    <div className="element-orb">{el.emoji}</div>
                    <div className="element-name">{lang === 'ar' ? el.arName : el.name}</div>
                    <span className="element-ability">{el.ability}</span>
                    <p className="element-desc">{el.desc}</p>
                    <div className="stat-row">
                      <div className="stat-line">
                        <span>PWR</span>
                        <div className="stat-track"><div className="stat-fill" style={{ width: `${el.stats.power}%` }} /></div>
                      </div>
                      <div className="stat-line">
                        <span>SPD</span>
                        <div className="stat-track"><div className="stat-fill" style={{ width: `${el.stats.speed}%` }} /></div>
                      </div>
                      <div className="stat-line">
                        <span>RCH</span>
                        <div className="stat-track"><div className="stat-fill" style={{ width: `${el.stats.reach}%` }} /></div>
                      </div>
                    </div>
                  </TiltCard>
                ))}
              </div>
            </section>

            {/* 22 Arabian Fighters & Signature Outfit-Matched Hammers */}
            <section className="section" id="fighters">
              <div className="section-header">
                <h2 className="section-title">{copy.fightersTitle}</h2>
                <p className="section-sub">{copy.fightersSub}</p>
              </div>

              <div className="region-filters">
                {regions.map((r) => (
                  <button
                    key={r}
                    type="button"
                    className={`world-tab ${regionFilter === r ? 'active' : ''}`}
                    onClick={() => setRegionFilter(r)}
                  >
                    {r}
                  </button>
                ))}
              </div>

              <div className="fighters-grid">
                {visibleFighters.map((f) => (
                  <TiltCard
                    key={f.id}
                    className="fighter-card"
                    style={{ '--f-head': f.head, '--f-accent': f.accent, '--f-trim': f.trim }}
                  >
                    <div className="fighter-media">
                      <img src={`/assets/portraits/${f.id}.jpg`} alt={`${f.name} — ${f.country}`} loading="lazy" />
                      <span className="fighter-cry">“{f.cry}”</span>
                    </div>
                    <div className="fighter-body">
                      <div className="fighter-top">
                        <span className="fighter-name">{f.flag} {f.name}</span>
                        <span className="fighter-country">{lang === 'ar' ? f.arCountry : f.country}</span>
                      </div>
                      <div className="hammer-tag">
                        <span>🔨</span>
                        <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{f.hammer}</span>
                        <span className="hammer-swatches">
                          <span className="swatch" style={{ background: f.head }} />
                          <span className="swatch" style={{ background: f.accent }} />
                          <span className="swatch" style={{ background: f.trim }} />
                        </span>
                      </div>
                    </div>
                  </TiltCard>
                ))}
              </div>
            </section>

            {/* 5 Massive 6-Tier Worlds */}
            <section className="section" id="worlds">
              <div className="section-header">
                <h2 className="section-title">{copy.worldsTitle}</h2>
                <p className="section-sub">{copy.worldsSub}</p>
              </div>
              <div className="worlds-grid">
                {WORLDS.map((w, i) => (
                  <TiltCard
                    key={w.id}
                    className="world-card"
                    onClick={() => {
                      setWorldIdx(i);
                      navigate('home', 'play-stage');
                    }}
                  >
                    <img src={w.image} alt={w.name} loading="lazy" />
                    <div className="world-overlay">
                      <div className="world-badges">
                        <span className="world-chip">{w.hazard}</span>
                        <span className="world-chip">🎵 {w.music}</span>
                      </div>
                      <h3 style={{ color: w.accent }}>{w.name}</h3>
                      <p>{w.subtitle}</p>
                    </div>
                  </TiltCard>
                ))}
              </div>
            </section>

            {/* Modern Touch Controls & iOS Download CTA */}
            <section className="section">
              <div className="legal-card cta-banner">
                <h2 style={{ color: '#ffd166' }}>{copy.controlsTitle}</h2>
                <p>{copy.controlsSub}</p>
                <div className="cta-banner-actions">
                  <a href="#play-stage" className="btn-primary">⚔️ Play Mini-Brawl Again</a>
                  <button type="button" className="btn-secondary" onClick={() => navigate('support')}>
                    🍎 iOS / TestFlight Info &amp; Support
                  </button>
                </div>
              </div>
            </section>
          </main>
        )}

        <footer>
          © 2026 Momin Abdelrahman • Hammer Brawl v{APP_VERSION} • iOS, iPadOS &amp; Apple Silicon Mac
        </footer>
      </div>
    </>
  );
}

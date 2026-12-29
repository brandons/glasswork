// Glasswork: follows the macOS light/dark appearance.
// Spotify forces its web view into dark mode, so prefers-color-scheme always reports dark.
// The glasswork-helper helper (see install.sh) serves the real system appearance on localhost.
(function Glasswork() {
  // Stamped by tools/package.sh (the release tag) and by the install and update scripts (whether a background
  // job installs new releases). A copy loaded straight from the repository, as the Marketplace does, stays "dev".
  const VERSION = "dev";
  const UPDATES = "manual";
  const ENDPOINT = "http://127.0.0.1:47391";
  const root = document.documentElement;
  const LIGHT_CLASS = "gw-light";
  // Text printed directly on photos stays white, as it does over photos in macOS.
  const KEEP_DARK = [
    ".main-nowPlayingView-container [style*=background-image]",
    // Artists without a banner photo get Spotify's plain tinted header (containerNormal) instead.
    "[data-testid=artist-page] [data-testid=entity-header]:not(.main-entityHeader-containerNormal)",
    ".main-view-container:has([data-testid=background-image]) [data-testid=entity-header]",
    // Photos with a dark scrim set inline, like the artist About card.
    "[style*='background-image: linear-gradient'][style*='url(']",
    // Release cards in Home's Following feed, tinted with the artwork's color.
    ".main-home-content > section [style*='--background-color']",
    // Home's big preview cards (artwork or video behind the text).
    ".main-home-content [data-encore-id=box][style*='--background-color']",
    // Search's Browse cards, filled with a dark genre color inline.
    ".main-gridContainer-gridContainer a > [style^='background-color']",
  ];

  // Spotify ships a complete light palette (.encore-light-theme) that it never uses on desktop.
  // Re-target those rules at the root so light mode uses Spotify's own light tokens. spicetify's
  // replace_colors turned their hex values into --spice-* vars, which Glasswork flips in light mode, so
  // resolve them to the dark-mode literals first.
  // Spotify adds stylesheets as views load; each one is converted once into its own small sheet, so
  // a new view costs a scan of its own rules rather than a rebuild of every rule in the app.
  const darkSpice = {};
  let darkTokens = "";
  const lightAnimations = new Set();
  const animated = new Map();
  const converted = new Map();
  let sheetCount = 0;

  // The --spice-* values never change, so they are read once. The light class (and the macOS accent
  // override) come off just long enough to read Spotify's own dark values.
  function readDarkSpice() {
    if (Object.keys(darkSpice).length) return;
    const wasLight = root.classList.contains(LIGHT_CLASS);
    const wasAccent = root.classList.contains("gw-accent-macos");
    root.classList.remove(LIGHT_CLASS, "gw-accent-macos");
    const cs = getComputedStyle(root);
    for (const name of [...cs].filter((n) => n.startsWith("--spice-"))) darkSpice[name] = cs.getPropertyValue(name).trim();
    root.classList.toggle(LIGHT_CLASS, wasLight);
    root.classList.toggle("gw-accent-macos", wasAccent);
  }
  const spice = (name) => darkSpice[`--spice-${name}`] ?? "";
  const resolve = (text) =>
    text
      .replace(/var\(--spice-rgb-([a-z-]+)\)/g, (_, n) => spice(`rgb-${n}`))
      .replace(/var\(--spice-([a-z-]+)\)/g, (_, n) => spice(n));

  function lightRules(sheet) {
    let css = "";
    const walk = (rules) => {
      for (const rule of rules) {
        if (rule instanceof CSSKeyframesRule) {
          const light = lightKeyframes(rule);
          if (light) { css += light; lightAnimations.add(rule.name); }
          continue;
        }
        if (rule.cssRules && !rule.selectorText) { walk(rule.cssRules); continue; }
        if (rule.style?.animationName) animated.set(rule.selectorText, rule.style.animationName);
        if (!rule.selectorText) continue;
        if (rule.selectorText.replace(/\s*,\s*/g, ",") === ".encore-dark-theme,.encore-dark-theme .encore-base-set") {
          darkTokens = resolve(rule.style.cssText);
          continue;
        }
        const light = lightFade(rule) + lightShadow(rule) + lightTint(rule) + lightPlaceholder(rule) + lightGrayText(rule);
        if (light) { css += light; continue; }
        // Glasswork's own rules (html.gw-*) are already written for both modes.
        if (!rule.selectorText.includes(".encore-light-theme") || rule.selectorText.includes(".gw-")) continue;
        const selector = rule.selectorText
          .split(",")
          .filter((s) => s.includes(".encore-light-theme"))
          // Spotify also nests .encore-light-theme islands (white arrow buttons) inside the dark UI;
          // they would read the flipped --spice-* values, so they get the resolved light tokens too.
          .map((s) => s.trim().replace(/^\.encore-light-theme/, `:is(html.${LIGHT_CLASS}, html.${LIGHT_CLASS} .encore-light-theme)`))
          .join(",");
        css += `${selector}{${resolve(rule.style.cssText)}}\n`;
      }
    };
    walk(sheet.cssRules);
    return css;
  }

  // Rules that depend on every sheet (animations defined in one and used in another, the dark token
  // set) live in one last sheet so they still win over the per-sheet ones.
  function finalRules() {
    let css = "";
    for (const [selectorText, name] of animated) {
      if (!lightAnimations.has(name)) continue;
      const selector = selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
      css += `${selector}{animation-name:${name}-gw-light}\n`;
    }
    // "Inverted" pieces (selected chips, tooltips) are white in dark mode, so they go dark in light mode.
    css += `html.${LIGHT_CLASS}.${LIGHT_CLASS} .encore-inverted-light-set.encore-inverted-light-set{${darkTokens}color:var(--text-base)}\n`;
    const selector = KEEP_DARK.flatMap((s) => s.split(",")).map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    // Glasswork's own control colors (user.css, html.gw-controls-mac) need their dark values there too.
    const darkControls = "--gw-fill:rgba(255,255,255,.12);--gw-fill-hover:rgba(255,255,255,.18);--gw-label:rgba(255,255,255,.88);--gw-secondary-label:rgba(255,255,255,.55);";
    css += `${selector}{${darkTokens}${darkControls}color:var(--text-base)}\n`;
    return css;
  }

  // Spotify writes blacks both as rgba() and as short/long hex (#0009, #00000080); normalize to rgba.
  const rgbaBlack = (text) =>
    text
      .replace(/#0{6}([0-9a-f]{2})\b/gi, (m, a) => `rgba(0, 0, 0, ${+(parseInt(a, 16) / 255).toFixed(3)})`)
      .replace(/#000([0-9a-f])\b/gi, (m, a) => `rgba(0, 0, 0, ${+(parseInt(a + a, 16) / 255).toFixed(3)})`)
      .replace(/#121212([0-9a-f]{2})\b/gi, (m, a) => `rgba(18, 18, 18, ${+(parseInt(a, 16) / 255).toFixed(3)})`);

  // Spotify shades headers, the Now Playing canvas and scroll edges with black gradients. Light mode
  // gets the same gradients in white, so those areas fade to the page instead of to black.
  // Black and Spotify's #121212 page color (shelf edge fades use it at 70%).
  const DARK = /rgba\((?:0, 0, 0|18, 18, 18), ([\d.]+)\)|oklch\(0\.18 0 0( \/ [\d.]+)?\)/g;
  function lightFade(rule) {
    // Gradients set through the `background` shorthand with var() stops leave backgroundImage empty.
    const source = rule.style.backgroundImage || (/gradient/.test(rule.style.background) ? rule.style.background : "");
    const image = rgbaBlack(source).replace(/oklch\(18% 0 0\s*(?:\/\s*([\d.]+))?\)/g,
      (m, a) => (a === undefined ? "oklch(0.18 0 0)" : `oklch(0.18 0 0 / ${a})`));
    if (!image || !image.includes("gradient") || !new RegExp(DARK.source).test(image)) return "";
    // Black scrims exist to make white type readable; a white one only needs to be half as strong
    // to do the same for black type, and keeps artwork visible.
    // Header scrims (black fading into the page color) keep full strength so tinted headers read
    // as a pale wash, like playlist headers; other fades are halved.
    const header = image.includes("var(--background-base)");
    const soften = (alpha) => (alpha >= 1 || header ? alpha : +(alpha * 0.5).toFixed(3));
    const light = image.replace(DARK, (m, a, oa) =>
      a !== undefined
        ? `rgba(255, 255, 255, ${soften(+a)})`
        : `oklch(1 0 0${oa || ""})`); // Now Playing canvas: full strength, its title sits right on the video
    const selector = rule.selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    return `${selector}{background-image:${light}}\n`;
  }

  // Translucent black fills (card tints, hover overlays, dimmers) become the same amount of white.
  // Some text is a hardcoded light gray (#ccc on the empty Listening activity panel): unreadable on white.
  function lightGrayText(rule) {
    const m = (rule.style.color || "").match(/^rgb\((\d+), (\d+), (\d+)\)$/);
    if (!m || m[1] !== m[2] || m[2] !== m[3] || +m[1] < 150 || +m[1] > 235) return "";
    const selector = rule.selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    return `${selector}{color:rgb(${255 - m[1]}, ${255 - m[1]}, ${255 - m[1]})}\n`;
  }

  // Loading rows are a dark gray skeleton image; inverted they become a light gray one.
  function lightPlaceholder(rule) {
    if (!(rule.style.backgroundImage || "").includes("--placeholder-image")) return "";
    const selector = rule.selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    return `${selector}{filter:invert(1)}\n`;
  }

  function lightTint(rule) {
    const bg = rule.style.backgroundColor || "";
    const selector = rule.selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    // Selection/active fills are "text color at 30%": white-on-black reads soft, black-on-white reads heavy.
    const text = bg.match(/^rgba\(var\(--spice-rgb-text\), ?([\d.]+)\)$/);
    if (text && +text[1] >= 0.2) return `${selector}{background-color:rgba(0, 0, 0, ${+(text[1] * 0.35).toFixed(3)})}\n`;
    const m = rgbaBlack(bg).match(/^rgba\(0, 0, 0, ([\d.]+)\)$/);
    if (!m || +m[1] >= 1) return "";
    return `${selector}{background-color:rgba(255, 255, 255, ${m[1]})}\n`;
  }

  // Black shadows tuned for a black UI turn into grey smudges on white. Drop the big ambient glows
  // (behind artwork) and keep small elevation shadows at a quarter strength, like macOS light mode.
  function lightShadow(rule) {
    const soft = softShadow(rule.style.boxShadow);
    if (soft === null) return "";
    const selector = rule.selectorText.split(",").map((s) => `html.${LIGHT_CLASS} ${s.trim()}`).join(",");
    return `${selector}{box-shadow:${soft}}\n`;
  }

  // Black shadows read as smudges on white: drop wide glows, keep tight ones at a quarter strength.
  function softShadow(text) {
    const shadow = rgbaBlack(text || "");
    if (!/rgba?\(0, 0, 0/.test(shadow) || shadow.includes("var(")) return null;
    const layers = shadow.split(/,(?![^(]*\))/).map((s) => s.trim());
    const kept = layers.flatMap((layer) => {
      if (!/rgba?\(0, 0, 0/.test(layer)) return [layer];
      const lengths = layer.replace(/rgba?\([^)]*\)/, "").match(/-?[\d.]+px|\b0\b/g) || [];
      if (parseFloat(lengths[2] || "0") >= 24) return [];
      return [layer.replace(/rgba?\(0, 0, 0(?:, ([\d.]+))?\)/, (m, a) => `rgba(0, 0, 0, ${+((a === undefined ? 1 : +a) * 0.25).toFixed(3)})`)];
    });
    return kept.length ? kept.join(", ") : "none";
  }

  // Scroll-in headers (Now Playing) animate their shadow, which plain rules can't override, so
  // light mode swaps in a copy of the animation with soft shadows.
  function lightKeyframes(rule) {
    let changed = false;
    const frames = [...rule.cssRules].map((frame) => {
      const soft = softShadow(frame.style.boxShadow);
      if (soft === null) return frame.cssText;
      changed = true;
      return `${frame.keyText}{${frame.style.cssText.replace(/box-shadow:[^;]*;?/, `box-shadow:${soft};`)}}`;
    });
    return changed ? `@keyframes ${rule.name}-gw-light{${frames.join("")}}\n` : "";
  }

  function installTokens() {
    readDarkSpice();
    const live = new Set(document.styleSheets);
    let changed = false;
    for (const [sheet, { style }] of converted) {
      if (!live.has(sheet)) { style.remove(); converted.delete(sheet); changed = true; }
    }
    for (const sheet of live) {
      if (sheet.ownerNode?.id?.startsWith("gw-")) continue;
      let count;
      try { count = sheet.cssRules.length; } catch { continue; } // cross-origin sheet
      const known = converted.get(sheet);
      if (known?.count === count) continue;
      let style = known?.style;
      if (!style) {
        style = document.createElement("style");
        style.id = `gw-light-sheet-${++sheetCount}`;
        document.head.append(style);
      }
      style.textContent = lightRules(sheet);
      converted.set(sheet, { count, style });
      changed = true;
    }
    if (!darkTokens) return false;
    if (changed) {
      let final = document.getElementById("gw-light-final");
      if (!final) {
        final = document.createElement("style");
        final.id = "gw-light-final";
      }
      final.textContent = finalRules();
      document.head.append(final);
      syncMiniPlayer();
    }
    return true;
  }

  const lightCss = () => [...document.querySelectorAll("style[id^='gw-light-']")].map((s) => s.textContent).join("");

  // The mini player is a separate Picture-in-Picture document with its own stylesheets, and its
  // .encore-dark-theme sits on an inner element rather than <html>, so light tokens must target that too.
  // Its stylesheet also hardcodes white text and paints an artwork-tinted dark gradient inline.
  const MINI_CSS = `
html.${LIGHT_CLASS} body { background: #ffffff; }
html.${LIGHT_CLASS} .encore-dark-theme, html.${LIGHT_CLASS} [style*="background: linear-gradient(rgb"] { background: #ffffff !important; }
html.${LIGHT_CLASS} [style*="--background-base"]::before { opacity: 0.4; }
html.${LIGHT_CLASS} .main-trackInfo-overlay, html.${LIGHT_CLASS} .main-trackInfo-overlay * { color: #000000 !important; }
`;
  function syncMiniPlayer() {
    const doc = window.documentPictureInPicture?.window?.document;
    if (!doc?.head || !darkTokens) return;
    let style = doc.getElementById("gw-light-tokens");
    if (!style) {
      style = doc.createElement("style");
      style.id = "gw-light-tokens";
      doc.head.append(style);
    }
    const css = lightCss().replaceAll(
      `:is(html.${LIGHT_CLASS}, html.${LIGHT_CLASS} .encore-light-theme)`,
      `:is(html.${LIGHT_CLASS}, html.${LIGHT_CLASS} .encore-light-theme, html.${LIGHT_CLASS} .encore-dark-theme)`,
    ) + MINI_CSS;
    if (style.textContent !== css) style.textContent = css;
    // Theme variables and user.css, so accents and the light palette match the main window.
    for (const name of ["colors.css", "user.css"]) {
      const source = document.querySelector(`link[href="${name}"]`);
      if (source && !doc.querySelector(`link[data-gw="${name}"]`)) {
        const link = doc.createElement("link");
        link.rel = "stylesheet";
        link.href = source.href;
        link.dataset.gw = name;
        doc.head.append(link);
      }
    }
    doc.documentElement.classList.toggle(LIGHT_CLASS, root.classList.contains(LIGHT_CLASS));
  }

  function watchMiniPlayer() {
    const pip = window.documentPictureInPicture;
    if (!pip) return;
    pip.addEventListener("enter", () => syncMiniPlayer());
    syncMiniPlayer();
  }

  function apply(mode) {
    const light = mode === "light";
    if (light === root.classList.contains(LIGHT_CLASS)) return;
    root.classList.add("gw-switching");
    root.classList.toggle(LIGHT_CLASS, light);
    syncAppearanceButton();
    syncMiniPlayer();
    setTimeout(() => root.classList.remove("gw-switching"), 400);
  }

  // Appearance setting: "auto" follows macOS. Stock Spotify forces its window dark, so the page
  // always reports dark and only Glasswork Helper knows the real setting; once the helper
  // has patched that out, the page's own color scheme is accurate and wins.
  const APPEARANCE = "gw:appearance";
  const scheme = matchMedia("(prefers-color-scheme: dark)");
  let systemMode = null;
  const appearance = () => localStorage.getItem(APPEARANCE) || "auto";
  const windowFollowsSystem = () => !scheme.matches || systemMode === "dark";
  function applyAppearance() {
    const pref = appearance();
    const auto = windowFollowsSystem() ? (scheme.matches ? "dark" : "light") : systemMode || "dark";
    apply(pref === "auto" ? auto : pref);
    // The window chrome (border, traffic lights) is dark whenever the page's scheme is; in light mode
    // that needs the painted backing behind the traffic lights.
    root.classList.toggle("gw-dark-chrome", scheme.matches);
  }
  scheme.addEventListener("change", applyAppearance);

  // Whether Glasswork Helper has answered on this Mac, remembered so the light and dark button's default
  // doesn't flash on at launch while the helper connects. It's forgotten if a session starts without it.
  const HELPER = "gw:helper";
  let helperAnswered = false;
  function connect() {
    const events = new EventSource(`${ENDPOINT}/events`);
    events.onmessage = (e) => {
      systemMode = e.data.trim();
      helperAnswered = true;
      if (!localStorage.getItem(HELPER)) { localStorage.setItem(HELPER, "1"); applyFilters(); }
      applyAppearance();
    };
    // EventSource retries on its own; until the helper answers, auto mode stays dark.
    events.onerror = () => {
      if (!helperAnswered && localStorage.getItem(HELPER)) { localStorage.removeItem(HELPER); applyFilters(); }
      if (events.readyState === EventSource.CLOSED) setTimeout(connect, 5000);
    };
  }

  // Spotify loads each view's CSS lazily (Home, Search, ...); rescan whenever a stylesheet arrives.
  function watchStylesheets() {
    let pending = 0;
    const rescan = () => {
      clearTimeout(pending);
      pending = setTimeout(installTokens, 0);
    };
    new MutationObserver((mutations) => {
      for (const m of mutations) {
        for (const node of m.addedNodes) {
          if (node.id?.startsWith("gw-")) continue;
          if (node.tagName === "LINK" && node.rel === "stylesheet") node.addEventListener("load", rescan, { once: true });
          else if (node.tagName === "STYLE") rescan();
        }
      }
    }).observe(document.head, { childList: true });
  }

  // Clutter filters, set from a "Theme" section the theme adds to Spotify's Settings page.
  const FILTERS = [
    { key: "podcasts", label: "Hide podcasts and shows", detail: "Removes podcast and show shelves from Home." },
    { key: "audiobooks", label: "Hide audiobooks", detail: "Removes audiobook shelves from Home." },
    { key: "promotions", label: "Hide promotions", detail: "Removes announcements and banners like Meet DJ from Home." },
    { key: "studio", label: "Hide Spotify Studio", detail: "Removes the Studio button from the top bar." },
    { key: "social", label: "Hide Jam and friend activity", detail: "Removes the Listening activity button and Jam invitations." },
    { key: "arrowcursor", label: "Arrow cursor", detail: "Buttons and rows keep the arrow pointer, like other Mac apps.", className: "gw-arrow-cursor" },
    { key: "macshortcuts", label: "Mac keyboard shortcuts", detail: "⌘[ and ⌘] go back and forward, and ⌃⌘S shows or hides the sidebar, as in Finder and Music.", className: "gw-mac-shortcuts" },
    { key: "edgefades", label: "Clean scroll edges", detail: "Rows that scroll sideways end cleanly, without shading over the artwork at their edges.", className: "gw-no-edge-fades" },
    { key: "compactheaders", label: "Compact headers", detail: "Smaller titles and artwork at the top of playlists and albums.", className: "gw-compact-headers" },
    { key: "compactlibrary", label: "Compact library", detail: "Single-line rows with small artwork, like a Mac sidebar.", className: "gw-compact-library" },
    { key: "expandlyrics", label: "Expand lyrics in Now Playing", detail: "Opens the whole Lyrics card in the Now Playing sidebar for each song, instead of a short preview.", className: "gw-expand-lyrics" },
    { key: "remotedevice", label: "Show remote playback on the devices button", detail: "When music plays on another device, the devices button turns the accent color instead of Spotify showing a blue banner under the player.", className: "gw-remote-button" },
    { key: "nowplaying", label: "Simplify Now Playing", detail: "Shows only the song and the queue in the Now Playing sidebar." },
    { key: "smartshuffle", label: "Hide Smart Shuffle and DJ", detail: "Shuffle switches between on and off, and DJ entry points are removed." },
    { key: "preload", label: "Preload on hover", detail: "Artists and albums start loading when the pointer rests on them, so they open sooner.", className: "gw-preload" },
    { key: "lyrics", label: "Fill in missing lyrics", detail: "When Spotify has no lyrics for a song, looks it up on LRCLIB, a free lyrics database. Sends the song's title and artist to lrclib.net.", className: "gw-lrclib" },
    { key: "appearancebutton", label: "Light and dark button", detail: "Adds a button to the toolbar that switches between light and dark. On unless Glasswork Helper is installed on a Mac, since without it Automatic can't follow the system.", className: "gw-appearance-toggle" },
    { key: "refraction", label: "Refraction", detail: "Toolbar buttons bend the page behind them at their edges, like Liquid Glass. Uses a little more graphics power while scrolling.", className: "gw-refraction", mac: true },
    { key: "instantart", label: "Instant artwork", detail: "Artwork appears at once instead of fading in.", className: "gw-instant-art" },
  ];
  // Settings > Theme. Style sets the whole design; everything else works with either style.
  const GROUPS = [
    { title: "", items: ["style"] },
    { title: "Appearance", items: ["appearance", "appearancebutton", "lightwindow", "appicon", "accent", "player", "density", "refraction"] },
    { title: "Home", items: ["podcasts", "audiobooks", "promotions"] },
    { title: "Now Playing", items: ["expandlyrics", "nowplaying"] },
    { title: "Playback and social", items: ["lyrics", "smartshuffle", "social", "studio"] },
  ];

  // Looks shown as menus, stored as gw:<key>; the first option is the default.
  const LOOKS = {
    style: {
      label: "Style",
      options: [["mac", "Mac"], ["spotify", "Spotify"]],
      details: {
        mac: "Spotify as a Mac app: a glass toolbar, sidebars beside the page, the system font, Mac menus and controls, the arrow cursor and Finder's keyboard shortcuts.",
        spotify: "Spotify's own layout, with Glasswork's light mode and the options below.",
      },
    },
    accent: { label: "Accent color", options: [["spotify", "Spotify green"], ["macos", "macOS"]] },
    player: { label: "Player", options: [["floating", "Floating"], ["spotify", "Docked"]], mac: true },
    density: { label: "Density", options: [["standard", "Standard"], ["compact", "Compact"]] },
  };
  // Mac style is one fixed design, applied through the classes user.css is written against
  // (html.gw-<key>-<value>), together with the Mac switches.
  const MAC = { font: "system", layout: "panes", menus: "mac", toolbar: "mac", searchfield: "right", controls: "mac", account: "sidebar", libraryheader: "mac" };
  const MAC_SWITCHES = ["arrowcursor", "macshortcuts", "edgefades", "remotedevice"];
  const look = (key) => key in MAC
    ? (look("style") === "mac" ? MAC[key] : "spotify")
    : localStorage.getItem(`gw:${key}`) || LOOKS[key].options[0][0];

  // Before Style, each part of the design was its own setting: the Mac toolbar stood for the Mac
  // design, and the two compact switches become Density.
  function migrateSettings() {
    if (localStorage.getItem("gw:style") || !localStorage.getItem("gw:toolbar") && !localStorage.getItem(STORE)) return;
    localStorage.setItem("gw:style", localStorage.getItem("gw:toolbar") === "mac" ? "mac" : "spotify");
    const old = storedFilters();
    if (old.compactheaders || old.compactlibrary) localStorage.setItem("gw:density", "compact");
    // The player was docked unless chosen otherwise; Floating is only the default for new installs.
    if (!localStorage.getItem("gw:player")) localStorage.setItem("gw:player", "spotify");
    for (const key of Object.keys(MAC)) localStorage.removeItem(`gw:${key}`);
  }
  function applyLooks() {
    const mac = look("style") === "mac";
    // With the docked player the sidebar ends at the bar, so the account button stays in the toolbar.
    const floating = mac && look("player") === "floating";
    for (const [key, value] of Object.entries(MAC)) root.classList.toggle(`gw-${key}-${value}`, mac && (key !== "account" || floating));
    root.classList.toggle("gw-accent-macos", look("accent") === "macos");
    root.classList.toggle("gw-player-floating", floating);
    applyFilters();
    syncSearchPlaceholder();
    requestAnimationFrame(placeAccount);
  }

  // The account button stays where Spotify renders it (its menu anchors to it) and is pinned over the
  // bottom of the library with position: fixed, so it needs the library's current box.
  function placeAccount() {
    const nav = document.querySelector(".Root__nav-bar");
    if (!nav) return;
    const r = nav.getBoundingClientRect();
    // Spotify's expanded Now Playing view hides the page and slides the library off the window's left
    // edge. The toolbar then only needs to clear the window controls, and the view (the grid item in the
    // library's row) runs under the toolbar and the player like a page.
    const main = document.querySelector(".Root__main-view");
    const expanded = !!main && getComputedStyle(main).display === "none";
    if (expanded !== root.classList.contains("gw-np-expanded")) {
      root.classList.toggle("gw-np-expanded", expanded);
      syncPanelWidth();
    }
    const view = expanded ? [...(nav.parentElement?.children || [])].find((c) => !/\bRoot__/.test(c.className) && ("gwNpExpanded" in c.dataset || getComputedStyle(c).gridRowStart === "left-sidebar")) : null;
    for (const old of document.querySelectorAll("[data-gw-np-expanded]")) if (old !== view) delete old.dataset.gwNpExpanded;
    if (view) view.dataset.gwNpExpanded = "";
    root.style.setProperty("--gw-sidebar-left", `${expanded ? 0 : r.left}px`);
    root.style.setProperty("--gw-sidebar-width", `${expanded ? 68 : r.width}px`);
    root.style.setProperty("--gw-sidebar-bottom", `${innerHeight - r.bottom}px`);
    // The page runs under the library by its width (user.css), except when Spotify widens the library
    // over the whole window, where that would feed back into the library's own width.
    const full = !!nav.querySelector("button[aria-label='Minimize Your Library']");
    root.style.setProperty("--gw-page-inset", `${full ? 0 : r.width}px`);
    // From Spotify's own toggle rather than the width, which user.css sets while collapsed.
    const collapsed = nav.querySelector("button[aria-label='Open Your Library']") ? true
      : nav.querySelector("button[aria-label='Collapse Your Library']") ? false : r.width < 120;
    if (collapsed !== root.classList.contains("gw-sidebar-collapsed")) root.classList.toggle("gw-sidebar-collapsed", collapsed);
    requestAnimationFrame(fitSearch);
  }
  let observedNav = null, observedMain = null;
  const navObserver = new ResizeObserver(placeAccount);
  function watchSidebar() {
    // The expanded Now Playing view hides the page (it drops to no size) without adding elements of its own.
    const main = document.querySelector(".Root__main-view");
    if (main && main !== observedMain) {
      if (observedMain) navObserver.unobserve(observedMain);
      navObserver.observe(main);
      observedMain = main;
    }
    const nav = document.querySelector(".Root__nav-bar");
    if (!nav || nav === observedNav) return;
    if (observedNav) navObserver.unobserve(observedNav);
    observedNav = nav;
    navObserver.observe(nav);
  }
  addEventListener("resize", placeAccount);

  // The right panel's width, for pages that run underneath it (user.css, Toolbar layout: Mac).
  let observedPanel = null;
  function syncPanelWidth() {
    const panel = document.querySelector(".Root__right-sidebar");
    // The expanded Now Playing view covers the panel.
    const open = panel?.querySelector(".Root__right-sidebar-expanded") && !root.classList.contains("gw-np-expanded");
    const width = `${open ? Math.round(panel.getBoundingClientRect().width) : 0}px`;
    if (root.style.getPropertyValue("--gw-panel-width") !== width) root.style.setProperty("--gw-panel-width", width);
    // The panel button rests 50px from the toolbar's end (94px with the account there) and slides left
    // only once the panel is wider than that.
    const shift = `${Math.max(parseInt(width) - (root.classList.contains("gw-account-sidebar") ? 64 : 108), 0)}px`;
    if (root.style.getPropertyValue("--gw-panel-shift") !== shift) root.style.setProperty("--gw-panel-shift", shift);
    requestAnimationFrame(fitSearch);
  }
  const panelObserver = new ResizeObserver(syncPanelWidth);
  const panelMutations = new MutationObserver(() => { syncPanelWidth(); syncPanelMotion(); });
  function watchPanel() {
    syncPanelWidth();
    const panel = document.querySelector(".Root__right-sidebar");
    if (!panel || panel === observedPanel) return;
    if (observedPanel) panelObserver.unobserve(observedPanel);
    observedPanel = panel;
    panelObserver.observe(panel);
    panelMutations.disconnect();
    panelMutations.observe(panel, { childList: true, subtree: true, attributes: true, attributeFilter: ["class"] });
    syncPanelMotion();
  }

  // Panel motion (user.css): the panel slides in when it opens, and a copy of it slides out when it
  // closes, since Spotify removes its content at once. Switching views (Now Playing, Queue, Friend
  // Activity) drops the outgoing view straight away; Spotify would otherwise show both views on top
  // of each other while one fades.
  const viewOrder = new WeakMap();
  let viewCount = 0;
  let panelWasOpen = null;
  let openCopy = null;
  let copyPending = 0;
  let panelMotionTimer = 0;
  // Spotify squeezes the panel's content as it closes, so the copy that slides out is taken while it
  // is fully open, at most every half second when the browser is idle.
  function copyOpenPanel() {
    if (copyPending) return;
    copyPending = setTimeout(() => requestIdleCallback(() => {
      copyPending = 0;
      const expanded = document.querySelector(".Root__right-sidebar .Root__right-sidebar-expanded");
      if (expanded) openCopy = expanded.cloneNode(true);
    }, { timeout: 1000 }), 500);
  }
  function syncPanelMotion() {
    const panel = document.querySelector(".Root__right-sidebar");
    if (!panel) return;
    const expanded = panel.querySelector(".Root__right-sidebar-expanded");
    const views = expanded ? [...expanded.querySelectorAll("aside")].filter((a) => !a.parentElement.closest("aside")) : [];
    for (const view of views) if (!viewOrder.has(view)) viewOrder.set(view, ++viewCount);
    const newest = views.reduce((m, v) => (!m || viewOrder.get(v) > viewOrder.get(m) ? v : m), null);
    for (const view of views) {
      if ((view !== newest) !== view.hasAttribute("data-gw-leaving")) view.toggleAttribute("data-gw-leaving", view !== newest);
    }
    const open = !!expanded;
    const animate = panelWasOpen !== null && open !== panelWasOpen && root.classList.contains("gw-layout-panes") &&
      root.classList.contains("gw-searchfield-right") && !matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (animate && open) {
      root.classList.add("gw-panel-entering");
      clearTimeout(panelMotionTimer);
      panelMotionTimer = setTimeout(() => root.classList.remove("gw-panel-entering"), 320);
    } else if (animate && openCopy) {
      const rect = panel.getBoundingClientRect();
      const ghost = document.createElement("div");
      ghost.className = "Root__right-sidebar gw-panel-ghost";
      ghost.style.cssText = `top:${rect.top}px !important;height:${rect.height}px !important;width:${panel.dataset.gwWidth || 0}px !important;min-width:0 !important;visibility:visible !important`;
      ghost.append(openCopy);
      openCopy = null;
      document.body.append(ghost);
      ghost.addEventListener("animationend", () => ghost.remove(), { once: true });
      setTimeout(() => ghost.remove(), 600);
    }
    panelWasOpen = open;
    if (expanded) {
      copyOpenPanel();
      const width = Math.round(panel.getBoundingClientRect().width);
      if (width) panel.dataset.gwWidth = width;
    }
  }

  // Spotify's page bar shows its play button and title once the header scrolls away, marked only by a
  // hashed class it sets a moment after scrolling; user.css fills the bar's lower strip only while
  // they show.
  let observedBar = null;
  const barObserver = new MutationObserver(() => syncPageBar());
  function syncPageBar() {
    const bar = document.querySelector(".main-topBar-container");
    if (!bar) return;
    if (bar !== observedBar) {
      barObserver.disconnect();
      observedBar = bar;
      barObserver.observe(bar, { attributes: true, attributeFilter: ["class"], subtree: true });
      // The title fades in and out, and reports itself hidden until a fade-in ends; it counts as shown
      // from the moment it starts fading in, and until it has faded out.
      bar.addEventListener("transitionend", () => syncPageBar());
      bar.addEventListener("transitioncancel", () => syncPageBar());
    }
    const first = bar.querySelector(".main-topBar-topbarContent")?.firstElementChild;
    const fadingIn = !!first?.getAnimations().some((a) => a.transitionProperty === "opacity" && +a.effect.getKeyframes().at(-1)?.opacity > 0.5);
    const titled = !!first && (getComputedStyle(first).visibility === "visible" || fadingIn);
    if (bar.hasAttribute("data-gw-titled") !== titled) bar.toggleAttribute("data-gw-titled", titled);
    syncGlassBackdrop();
  }

  // Glass stays clear over dark content and turns denser over bright content (as Apple's does), so
  // white glyphs keep reading: sample what the page paints under the toolbar.
  function syncGlassBackdrop() {
    const view = document.querySelector(".Root__main-view");
    if (!view || !root.classList.contains("gw-toolbar-mac")) return;
    const r = view.getBoundingClientRect();
    let bright = false;
    for (const x of [r.left + r.width * 0.3, r.left + r.width * 0.6]) {
      for (const el of document.elementsFromPoint(x, 32)) {
        if (el.closest(".Root__globalNav, .Root__right-sidebar, .Root__nav-bar")) continue;
        const style = getComputedStyle(el);
        let opacity = 1;
        for (let p = el; p && p !== root; p = p.parentElement) opacity *= +getComputedStyle(p).opacity;
        if (opacity < 0.5) continue;
        if (/url\((?!"?data:image\/svg)/.test(style.backgroundImage)) { bright = true; break; }
        const m = style.backgroundColor.match(/[\d.]+/g);
        if (!m || (m[3] !== undefined && +m[3] < 0.5)) continue;
        const [red, green, blue] = m.map(Number);
        // Spotify darkens page colors with a black gradient drawn over them (Home, playlist headers).
        const shade = style.backgroundImage.match(/gradient\([^,]*?rgba\(0, 0, 0, ([\d.]+)\)/);
        const visible = shade ? 1 - Number(shade[1]) : 1;
        if ((0.2126 * red + 0.7152 * green + 0.0722 * blue) * visible > 140) bright = true;
        break;
      }
      if (bright) break;
    }
    if (root.classList.contains("gw-glass-bright") !== bright) root.classList.toggle("gw-glass-bright", bright);
  }
  // Refraction: each toolbar and library control gets an SVG lens sized to it. Near the rim the displacement map
  // samples the page from further inside, along the edge's normal, the way a curved glass edge bends
  // light; the middle shows the page lightly blurred. user.css chains the lens before the glass tone.
  const LENS_CONTROLS = ".main-globalNav-historyButtons, .spicetify-sc-scroller > div, .main-actionButtons, .main-globalNav-searchContainer > button[aria-label=Home], .main-globalNav-searchInputSection input, .Root__globalNav [data-testid=user-widget-link], .gw-panel-button, .Root__nav-bar .x-filterBox-filterInputContainer, .main-yourLibraryX-headerContent > div:has(> button[aria-label=Create]), .Root__nav-bar button[aria-label=Create], html.gw-player-floating .Root__now-playing-bar";
  // The middle shows the page lightly frosted; the rim bends it strongly, the floating player's most.
  // The player bends deeply only at its round ends and in a thin band along its long edges, like Apple
  // Music's, so the song and controls sit over calm glass.
  const lensShape = (el) => el.classList.contains("Root__now-playing-bar") ? { bezel: 22, edge: 8, scale: 90, blur: 2.5, spread: 0.05 } : { bezel: 14, edge: 14, scale: 40, blur: 1.5, spread: 0.04 };
  let lensDefs = null, lensCount = 0;
  const lensRules = document.createElement("style");
  lensRules.id = "gw-lens-rules";
  const lensObserver = new ResizeObserver((entries) => { for (const e of entries) drawLens(e.target); });
  // Red, green and blue bend by slightly different amounts, so the rim splits color a little, as glass does.
  const channels = (scale, spread) => ["1 0 0", "0 1 0", "0 0 1"].map((pick, i) => {
    const [r, g, b] = pick.split(" ");
    return `<feDisplacementMap in="soft" in2="map" scale="${scale * (1 + spread * i)}" xChannelSelector="R" yChannelSelector="G" result="bent${i}"/><feColorMatrix in="bent${i}" type="matrix" values="${r} 0 0 0 0 0 ${g} 0 0 0 0 0 ${b} 0 0 0 0 0 1 0" result="c${i}"/>`;
  }).join("") + '<feComposite in="c0" in2="c1" operator="arithmetic" k2="1" k3="1" result="c01"/><feComposite in="c01" in2="c2" operator="arithmetic" k2="1" k3="1"/>';
  function drawLens(el) {
    if (!lensDefs) return;
    const W = Math.round(el.offsetWidth), H = Math.round(el.offsetHeight);
    const radius = Math.min(H / 2, W / 2, parseFloat(getComputedStyle(el).borderTopLeftRadius) || H / 2);
    const { bezel, edge, scale, blur, spread } = lensShape(el);
    // The rim pulls the page from at most 80% of the corner radius inward; any further and it would
    // reach past the middle and show the page upside down.
    const pull = Math.min(scale, (1.6 * radius) / (1 + 2 * spread));
    const key = `${W}x${H}r${radius}`;
    if (!W || !H || el.dataset.gwLens === key) return;
    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    const context = canvas.getContext("2d");
    const map = context.createImageData(W, H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const px = x + 0.5 - W / 2, py = y + 0.5 - H / 2;
      const qx = Math.abs(px) - (W / 2 - radius), qy = Math.abs(py) - (H / 2 - radius);
      let depth, nx, ny;
      if (qx > 0 && qy > 0) { const l = Math.hypot(qx, qy); depth = radius - l; nx = qx / l; ny = qy / l; }
      else if (qx > qy) { depth = radius - qx; nx = 1; ny = 0; }
      else { depth = radius - qy; nx = 0; ny = 1; }
      const band = edge + (bezel - edge) * Math.min(1, Math.max(qx, 0) / radius);
      const t = depth < band ? 1 - Math.max(depth, 0) / band : 0;
      const bend = t * t;
      const i = (y * W + x) * 4;
      map.data[i] = 128 - Math.sign(px) * nx * bend * 127;
      map.data[i + 1] = 128 - Math.sign(py) * ny * bend * 127;
      map.data[i + 2] = 128;
      map.data[i + 3] = 255;
    }
    context.putImageData(map, 0, 0);
    if (!el.dataset.gwLensId) el.dataset.gwLensId = `gw-lens-${lensCount++}`;
    const id = el.dataset.gwLensId;
    lensDefs.querySelector(`#${id}`)?.remove();
    lensDefs.insertAdjacentHTML("beforeend", `<filter id="${id}" x="0" y="0" width="${W}" height="${H}" filterUnits="userSpaceOnUse" primitiveUnits="userSpaceOnUse" color-interpolation-filters="sRGB"><feGaussianBlur in="SourceGraphic" stdDeviation="${blur}" edgeMode="duplicate" result="soft"/><feImage href="${canvas.toDataURL()}" x="0" y="0" width="${W}" height="${H}" result="map"/>${channels(pull, spread)}</filter>`);
    // In a stylesheet rather than the element's style, which Spotify rewrites on some buttons.
    if (!lensRules.textContent.includes(`"${id}"`)) lensRules.textContent += `[data-gw-lens-id="${id}"]{--gw-lens:url(#${id})}`;
    el.dataset.gwLens = key;
  }
  function syncLens() {
    const on = root.classList.contains("gw-refraction") && root.classList.contains("gw-toolbar-mac");
    if (!on) {
      if (!lensDefs) return;
      lensObserver.disconnect();
      for (const el of document.querySelectorAll("[data-gw-lens]")) delete el.dataset.gwLens;
      lensDefs.remove();
      lensRules.remove();
      lensRules.textContent = "";
      lensDefs = null;
      return;
    }
    if (!document.body) return;
    if (!lensDefs) {
      lensDefs = document.createElementNS("http://www.w3.org/2000/svg", "svg");
      lensDefs.id = "gw-lens-filters";
      lensDefs.setAttribute("aria-hidden", "true");
      lensDefs.style.cssText = "position:absolute;width:0;height:0;pointer-events:none";
      document.body.append(lensDefs);
      document.head.append(lensRules);
    }
    for (const el of document.querySelectorAll("[data-gw-lens]")) {
      if (el.matches(LENS_CONTROLS)) continue;
      lensObserver.unobserve(el);
      delete el.dataset.gwLens;
    }
    for (const el of document.querySelectorAll(LENS_CONTROLS)) {
      if (el.dataset.gwLens) continue;
      lensObserver.observe(el);
      drawLens(el);
    }
  }

  // Mac windows gray their controls while another app is active.
  const syncWindowFocus = () => root.classList.toggle("gw-window-inactive", !document.hasFocus());
  addEventListener("blur", syncWindowFocus);
  addEventListener("focus", syncWindowFocus);
  syncWindowFocus();

  // Toolbar buttons show no tooltips, as in Mac toolbars, whose buttons are icons people already know.
  addEventListener("pointerover", (e) => {
    const over = !!e.target.closest?.(".Root__globalNav, .gw-panel-button, .main-yourLibraryX-header, .gw-library-filter");
    if (root.classList.contains("gw-toolbar-tips-off") !== over) root.classList.toggle("gw-toolbar-tips-off", over);
  }, { capture: true, passive: true });
  // With remote playback on the devices button, its tooltip names the device instead of "Connect to a device".
  // Spotify fills the tooltip after inserting it, so the label is renamed whenever its contents change.
  function nameRemoteDevice(tip) {
    const device = Spicetify.Platform?.ConnectAPI?.state?.activeDevice;
    const label = tip.querySelector("[role=tooltip]");
    if (!label || !device || device.isLocal) return;
    const text = `Playing on ${device.name}`;
    if (label.textContent !== text) label.textContent = text;
  }
  new MutationObserver((mutations) => {
    if (!root.classList.contains("gw-remote-button")) return;
    for (const m of mutations) {
      for (const node of m.addedNodes) {
        if (!node._tippy?.reference?.matches("[aria-describedby~=connect-message-nudge]")) continue;
        nameRemoteDevice(node);
        new MutationObserver(() => nameRemoteDevice(node)).observe(node, { childList: true, subtree: true, characterData: true });
      }
    }
  }).observe(document.body, { childList: true });
  let glassFrame = 0;
  addEventListener("scroll", () => {
    if (!glassFrame) glassFrame = requestAnimationFrame(() => { glassFrame = 0; syncGlassBackdrop(); });
  }, { capture: true, passive: true });

  const STORE = "gw:home-filters";
  const DJ = "37i9dQZF1EYkqdzj48dyYq";
  const storedFilters = () => { try { return JSON.parse(localStorage.getItem(STORE)) || {}; } catch { return {}; } };
  // The switches in effect: the stored ones, plus those that come with Style and Density, and the
  // speedups, which change nothing visible and are always on.
  const loadFilters = () => {
    const on = storedFilters();
    for (const key of MAC_SWITCHES) on[key] = look("style") === "mac";
    on.compactheaders = on.compactlibrary = look("density") === "compact";
    on.preload = on.instantart = true;
    if (!("refraction" in on)) on.refraction = true;
    if (!("appearancebutton" in on)) on.appearancebutton = /Windows/.test(navigator.userAgent) || !localStorage.getItem(HELPER);
    return on;
  };

  function applyFilters() {
    const on = loadFilters();
    for (const { key, className } of FILTERS) root.classList.toggle(className || `gw-hide-${key}`, !!on[key]);
    syncLens();
    addPanelButton();
    if (window.Spicetify?.Player?.data) loadLyrics();
  }

  // Shelves carry no type, so classify each by where its cards link.
  function tagHome() {
    const home = document.querySelector(".main-home-content");
    if (!home) return;
    for (const section of home.querySelectorAll(":scope > section")) {
      let kind = "";
      if (section.dataset.testid !== "component-shelf") {
        if (!section.querySelector("a[href^='/playlist/'], a[href^='/collection/'], a[href^='/album/'], a[href^='/artist/']")) kind = "promotions";
      } else {
        const hrefs = [...section.querySelectorAll("a[href]")].map((a) => a.getAttribute("href"));
        if (hrefs.some((h) => /^\/(author|audiobook)\//.test(h))) kind = "audiobooks";
        else if (hrefs.some((h) => /^\/(show|episode)\//.test(h))) kind = "podcasts";
      }
      if (kind) section.dataset.gwKind = kind;
      else delete section.dataset.gwKind;
      if (section.querySelector(`a[href='/playlist/${DJ}']`) || /^Meet DJ/.test(section.textContent)) section.dataset.gwDj = "";
    }
    const chips = { All: "all", Podcasts: "podcasts", Audiobooks: "audiobooks" };
    for (const chip of document.querySelectorAll(".Root__main-view .e-101111-legacy-chip")) {
      const kind = chips[chip.textContent.trim()];
      if (kind) chip.dataset.gwKind = kind;
    }
    selectMusic();
  }

  // Sidebar sections have no ids; tag each by its heading so the queue can stay when the rest hide.
  function tagNowPlaying() {
    const view = document.querySelector("aside[aria-label='Now playing view']");
    if (!view) return;
    for (const heading of view.querySelectorAll("h2")) {
      let section = heading;
      while (section.parentElement && section.parentElement !== view && section.parentElement.childElementCount < 3) section = section.parentElement;
      section.dataset.gwNp = heading.textContent.trim() === "Next in queue" ? "queue" : "extra";
    }
  }

  // Mac search fields say "Search"; Spotify's own text comes back when the Mac toolbar is off.
  function syncSearchPlaceholder() {
    const input = document.querySelector(".main-globalNav-searchInputSection input");
    if (!input) return;
    input.dataset.gwPlaceholder ??= input.placeholder;
    const text = look("toolbar") === "mac" ? "Search" : input.dataset.gwPlaceholder;
    if (input.placeholder !== text) input.placeholder = text;
  }

  function tagSocial() {
    for (const card of document.querySelectorAll("aside[aria-label='Listening activity'] li")) {
      if (card.querySelector("button[data-encore-id=buttonPrimary]") && /Jam/.test(card.textContent)) card.dataset.gwJam = "";
    }
  }

  // Shuffle cycles off, on, Smart Shuffle; with Smart Shuffle hidden, the step into it turns shuffle off.
  function watchShuffle() {
    const intercept = (e) => {
      if (!loadFilters().smartshuffle) return;
      const button = e.target.closest?.("button[aria-label^='Enable Smart Shuffle']");
      if (!button) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (e.type === "click") Spicetify.Platform.PlayerAPI.setShuffle(false);
    };
    for (const type of ["pointerdown", "mousedown", "pointerup", "mouseup", "click"]) document.addEventListener(type, intercept, true);
  }

  // Preload on hover. Spotify keeps no cache of its page queries, so the theme asks for an artist's or
  // album's page query while the pointer rests on a link, and hands that response to the page if it
  // asks for the same thing shortly after. The query hash and variables are copied from the last
  // request Spotify made for that page type, so the preload matches what the page will send.
  const PRELOADABLE = { artist: "queryArtistOverview", album: "getAlbum" };
  const PRELOAD_TTL = 30000;
  const seenQueries = {};
  const wanted = new Set();
  const preloaded = new Map();
  const queryKey = (op, variables) => `${op}:${JSON.stringify(variables, Object.keys(variables).sort())}`;

  function watchQueries() {
    const fetch = window.fetch;
    const ops = Object.values(PRELOADABLE);
    window.fetch = function (input, init) {
      let query;
      try {
        if (typeof init?.body === "string" && String(input?.url || input).includes("/pathfinder/")) query = JSON.parse(init.body);
      } catch { /* not JSON */ }
      const op = query?.operationName;
      if (!ops.includes(op) || !query.variables) return fetch.apply(this, arguments);
      seenQueries[op] = { variables: query.variables, sha256Hash: query.extensions?.persistedQuery?.sha256Hash };
      const key = queryKey(op, query.variables);
      const now = Date.now();
      for (const [k, { at }] of preloaded) if (now - at > PRELOAD_TTL) preloaded.delete(k);
      const send = () => fetch.call(this, input, init);
      const hit = preloaded.get(key);
      if (hit) return hit.response.then((r) => (r.ok ? r.clone() : send()), send);
      const response = send();
      if (!wanted.delete(key)) return response;
      // Callers each get a clone; the stored response stays unread so the page can have its own.
      preloaded.set(key, { at: now, response });
      return response.then((r) => r.clone());
    };
  }

  function preload(path) {
    const [, type, id] = path.split("/");
    const op = PRELOADABLE[type];
    const seen = seenQueries[op];
    if (!seen?.sha256Hash || !id || location.pathname === path) return;
    const variables = { ...seen.variables, uri: `spotify:${type}:${id}` };
    const key = queryKey(op, variables);
    if (preloaded.has(key) || wanted.has(key)) return;
    wanted.add(key);
    Spicetify.GraphQL.Request({ name: op, operation: "query", sha256Hash: seen.sha256Hash, value: null }, variables)
      .catch(() => wanted.delete(key));
  }

  function watchHover() {
    let pending = "";
    let timer = 0;
    document.addEventListener("pointerover", (e) => {
      if (!root.classList.contains("gw-preload")) return;
      const link = e.target.closest?.("a[href^='/artist/'], a[href^='/album/']");
      const libraryRow = e.target.closest?.("[data-encore-id=listRow]")?.querySelector("[id^='listrow-title-spotify:artist:'], [id^='listrow-title-spotify:album:']");
      const path = link?.getAttribute("href") || (libraryRow && "/" + libraryRow.id.split(":").slice(1).join("/"));
      if (path === pending) return;
      clearTimeout(timer);
      pending = path || "";
      if (path) timer = setTimeout(() => preload(path), 100);
    });
  }

  // Missing lyrics from LRCLIB. Spotify marks such songs has_lyrics=false and never asks for lyrics, so
  // Glasswork looks the song up itself, re-enables the lyrics button and draws the lines into Spotify's own
  // (empty) lyrics page, which already carries the song's lyric colors.
  const LRCLIB = "https://lrclib.net/api";
  const LRCLIB_HEADERS = { headers: { "Lrclib-Client": "Glasswork Spicetify theme" } };
  const SPEED_VERSION = /sped|speed|slowed|nightcore|reverb/i;
  const VERSION_TAG = /\s*[([][^)\]]*(sped|speed|slowed|nightcore|reverb|remix|version|edit|mix)[^)\]]*[)\]]|\s+-\s+.*(sped|speed|slowed|nightcore|reverb|remix|version|edit).*$/gi;
  const lyricsCache = new Map();
  let lyrics = null; // { uri, lines: [{ time, text }], synced }

  const parseLrc = (lrc, scale) =>
    lrc.split("\n").flatMap((line) => {
      const m = line.match(/^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/);
      return m ? [{ time: (+m[1] * 60 + +m[2]) * 1000 * scale, text: m[3].trim() }] : [];
    });

  async function findLyrics(item) {
    const name = item.name;
    const artist = item.artists?.[0]?.name || item.metadata?.artist_name || "";
    const seconds = item.duration.milliseconds / 1000;
    const exact = await fetch(`${LRCLIB}/get?${new URLSearchParams({ track_name: name, artist_name: artist, album_name: item.album?.name || "", duration: Math.round(seconds) })}`, LRCLIB_HEADERS);
    if (exact.ok) {
      const j = await exact.json();
      if (j.syncedLyrics) return { lines: parseLrc(j.syncedLyrics, 1), synced: true };
      if (j.plainLyrics) return { lines: j.plainLyrics.split("\n").map((text) => ({ time: 0, text })), synced: false };
    }
    // Versions (sped up, remixes) rarely have their own entry; fall back to the original song.
    const original = name.replace(VERSION_TAG, "").trim();
    if (original === name) return null;
    const found = await (await fetch(`${LRCLIB}/search?${new URLSearchParams({ track_name: original, artist_name: artist })}`, LRCLIB_HEADERS)).json();
    if (!Array.isArray(found)) return null;
    const best = found.find((r) => r.syncedLyrics) || found.find((r) => r.plainLyrics);
    if (!best) return null;
    // A sped-up or slowed version is the same song at another speed, so its timings scale; a remix's
    // structure differs, so it only gets the words.
    if (best.syncedLyrics && best.duration && (SPEED_VERSION.test(name) || Math.abs(best.duration - seconds) < 3)) {
      return { lines: parseLrc(best.syncedLyrics, seconds / best.duration), synced: true };
    }
    const words = best.plainLyrics || best.syncedLyrics.replace(/^\[[^\]]*\]\s?/gm, "");
    return { lines: words.split("\n").map((text) => ({ time: 0, text })), synced: false };
  }

  async function loadLyrics() {
    const item = Spicetify.Player.data?.item;
    lyrics = null;
    syncLyricsButton();
    if (!item || !root.classList.contains("gw-lrclib") || item.metadata?.has_lyrics !== "false") return;
    const uri = item.uri;
    if (!lyricsCache.has(uri)) lyricsCache.set(uri, findLyrics(item).catch(() => null));
    const found = await lyricsCache.get(uri);
    if (Spicetify.Player.data?.item?.uri !== uri) return;
    lyrics = found?.lines.length ? { uri, ...found } : null;
    syncLyricsButton();
    renderLyrics();
  }

  function syncLyricsButton() {
    const button = document.querySelector("[data-testid=lyrics-button]");
    if (!button) return;
    const ours = !!lyrics && root.classList.contains("gw-lrclib");
    if (ours) {
      button.disabled = false;
      button.dataset.gwLyrics = "";
      button.setAttribute("aria-label", "Lyrics");
      button.dataset.active = String(Spicetify.Platform.History.location.pathname === "/lyrics");
    } else if (button.dataset.gwLyrics !== undefined) {
      delete button.dataset.gwLyrics;
      button.disabled = Spicetify.Player.data?.item?.metadata?.has_lyrics === "false";
    }
  }

  function watchLyricsButton() {
    const open = (e) => {
      const button = e.target.closest?.("[data-testid=lyrics-button][data-gw-lyrics]");
      if (!button) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (e.type !== "click") return;
      const history = Spicetify.Platform.History;
      if (history.location.pathname === "/lyrics") history.goBack();
      else history.push("/lyrics");
    };
    for (const type of ["pointerdown", "mousedown", "pointerup", "mouseup", "click"]) document.addEventListener(type, open, true);
  }

  let lyricsFrame = 0;
  function renderLyrics() {
    const page = document.querySelector(".Root__main-view [style*='--lyrics-color-active']");
    const existing = document.getElementById("gw-lyrics");
    if (!page || !lyrics || Spicetify.Platform.History.location.pathname !== "/lyrics") {
      existing?.remove();
      page?.removeAttribute("data-gw-filled");
      return;
    }
    if (existing?.dataset.uri === lyrics.uri && page.contains(existing)) return;
    existing?.remove();
    const box = document.createElement("div");
    box.id = "gw-lyrics";
    box.dataset.uri = lyrics.uri;
    box.classList.toggle("gw-lyrics-synced", lyrics.synced);
    for (const { time, text } of lyrics.lines) {
      const line = document.createElement("div");
      line.className = "gw-lyrics-line";
      line.textContent = text || "♪";
      if (lyrics.synced) line.addEventListener("click", () => Spicetify.Player.seek(time));
      box.append(line);
    }
    const credit = document.createElement("div");
    credit.className = "gw-lyrics-credit";
    credit.textContent = "Lyrics from LRCLIB";
    box.append(credit);
    page.dataset.gwFilled = "";
    page.append(box);
    if (lyrics.synced) {
      cancelAnimationFrame(lyricsFrame);
      let current = -1;
      const tick = () => {
        if (!box.isConnected) return;
        const now = Spicetify.Player.getProgress();
        let index = -1;
        while (index + 1 < lyrics.lines.length && lyrics.lines[index + 1].time <= now) index++;
        if (index !== current) {
          const lines = box.querySelectorAll(".gw-lyrics-line");
          lines.forEach((el, i) => el.classList.toggle("gw-passed", i < index));
          lines[current]?.classList.remove("gw-current");
          lines[index]?.classList.add("gw-current");
          lines[index]?.scrollIntoView({ block: "center", behavior: current === -1 ? "auto" : "smooth" });
          current = index;
        }
        lyricsFrame = requestAnimationFrame(tick);
      };
      tick();
    }
  }

  // Expand the Now Playing lyrics card once per song, with Spotify's own "Show more", so choosing
  // "Show less" sticks until the next song.
  let lyricsCardSongUri = "";
  function expandLyricsCard() {
    if (!loadFilters().expandlyrics || !document.querySelector(".Root__right-sidebar-expanded")) return;
    const uri = Spicetify.Player.data?.item?.uri;
    if (!uri || uri === lyricsCardSongUri) return;
    const toggle = [...document.querySelectorAll("[data-testid=lyrics-npv-section] button")]
      .find((b) => /^Show (more|less)$/.test(b.textContent.trim()));
    if (!toggle) return;
    lyricsCardSongUri = uri;
    if (toggle.textContent.trim() === "Show more") toggle.click();
  }

  // Library header: Mac. Spotify's type chips (Playlists, Albums, Artists, ...) and its sort orders
  // become one menu beside the search field, as in Mail. It drives Spotify's own chips, so its filtering is unchanged.
  let knownScopes = (() => { try { return JSON.parse(localStorage.getItem("gw:library-scopes")) || []; } catch { return []; } })();
  const scopeChips = () => [...document.querySelectorAll(".Root__nav-bar [aria-label='Filter options'] [data-encore-id=chip]")];
  function readScopes() {
    const chips = scopeChips();
    const selected = chips.find((c) => c.getAttribute("aria-checked") === "true");
    if (!selected && chips.length) {
      const labels = chips.map((c) => c.textContent.trim());
      if (labels.join() !== knownScopes.join()) {
        knownScopes = labels;
        localStorage.setItem("gw:library-scopes", JSON.stringify(labels));
      }
    }
    return { scopes: knownScopes, selected: selected?.textContent.trim() || null };
  }
  async function selectScope(label) {
    const { selected } = readScopes();
    if (selected === label) return;
    if (selected) scopeChips().find((c) => c.textContent.trim() === selected)?.click();
    if (!label) return;
    for (let i = 0; i < 20; i++) {
      const chip = scopeChips().find((c) => c.textContent.trim() === label);
      if (chip && chip.getAttribute("aria-checked") !== "true" && !scopeChips().some((c) => c.getAttribute("aria-checked") === "true")) {
        chip.click();
        return;
      }
      await new Promise((r) => setTimeout(r, 50));
    }
  }
  const FILTER_GLYPH = '<svg viewBox="0 0 18 18" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" aria-hidden="true"><path d="M2 4.75h14M4.75 9h8.5M7.25 13.25h3.5"/></svg>';
  function openScopeMenu(button) {
    closeScopeMenu();
    const { scopes, selected } = readScopes();
    const menu = document.createElement("div");
    menu.className = "gw-scope-menu";
    menu.setAttribute("role", "menu");
    const item = (label, value) => {
      const row = document.createElement("button");
      row.className = "gw-scope-menu-item";
      row.setAttribute("role", "menuitemradio");
      row.setAttribute("aria-checked", String(selected === value));
      row.innerHTML = `<span class="gw-scope-menu-check">${selected === value ? "✓" : ""}</span><span>${label}</span>`;
      row.addEventListener("click", () => { closeScopeMenu(); selectScope(value); });
      return row;
    };
    const heading = (text) => {
      const h = document.createElement("div");
      h.className = "gw-scope-menu-heading";
      h.textContent = text;
      return h;
    };
    menu.append(heading("Show"), item("Everything", null), ...scopes.map((label) => item(label, label)));
    const sort = document.querySelector(".Root__nav-bar button[aria-controls=sort-and-view-picker]");
    if (sort) {
      const current = sort.textContent.trim();
      const line = document.createElement("div");
      line.className = "gw-scope-menu-separator";
      menu.append(line, heading("Sort By"), ...SORT_ORDERS.map((label) => {
        const row = document.createElement("button");
        row.className = "gw-scope-menu-item";
        row.setAttribute("role", "menuitemradio");
        row.setAttribute("aria-checked", String(current === label));
        row.innerHTML = `<span class="gw-scope-menu-check">${current === label ? "✓" : ""}</span><span>${label}</span>`;
        row.addEventListener("click", () => { closeScopeMenu(); selectSort(sort, label); });
        return row;
      }));
    }
    const hide = document.querySelector(".Root__nav-bar button[aria-label='Collapse Your Library']");
    if (hide) {
      const line = document.createElement("div");
      line.className = "gw-scope-menu-separator";
      const row = document.createElement("button");
      row.className = "gw-scope-menu-item";
      row.setAttribute("role", "menuitem");
      row.innerHTML = `<span class="gw-scope-menu-check"></span><span>Hide Library</span>${loadFilters().macshortcuts ? '<span class="gw-scope-menu-shortcut">⌃⌘S</span>' : ""}`;
      row.addEventListener("click", () => { closeScopeMenu(); hide.click(); });
      menu.append(line, row);
    }
    document.body.append(menu);
    const r = button.getBoundingClientRect();
    menu.style.left = `${Math.max(8, Math.min(r.left, innerWidth - menu.offsetWidth - 8))}px`;
    menu.style.top = `${r.bottom + 6}px`;
    menu.querySelector("[aria-checked=true]")?.focus();
    setTimeout(() => {
      addEventListener("pointerdown", closeOnOutside, true);
      addEventListener("keydown", closeOnEscape, true);
    });
  }
  const SORT_ORDERS = ["Recents", "Recently added", "Alphabetical", "Creator"];
  // Picks an order in Spotify's own sort menu, which stays hidden while it's driven.
  async function selectSort(sort, label) {
    root.classList.add("gw-sorting");
    try {
      if (!document.getElementById("sort-and-view-picker")) sort.click();
      for (let i = 0; i < 20 && !document.getElementById("sort-and-view-picker"); i++) await new Promise((r) => setTimeout(r, 25));
      const picker = document.getElementById("sort-and-view-picker");
      [...(picker?.querySelectorAll("[role=menuitemradio]") || [])].find((e) => e.textContent.trim() === label)?.click();
      await new Promise((r) => setTimeout(r, 50));
      if (document.getElementById("sort-and-view-picker")) sort.click();
    } finally {
      setTimeout(() => root.classList.remove("gw-sorting"), 150);
    }
  }
  function closeOnOutside(e) { if (!e.target.closest(".gw-scope-menu")) closeScopeMenu(); }
  function closeOnEscape(e) { if (e.key === "Escape") { e.stopPropagation(); closeScopeMenu(); } }
  function closeScopeMenu() {
    document.querySelector(".gw-scope-menu")?.remove();
    removeEventListener("pointerdown", closeOnOutside, true);
    removeEventListener("keydown", closeOnEscape, true);
  }
  // The active type filter shows as a token in the search field, as in Finder and Mail, so the
  // narrowed list is never a mystery; its × clears it.
  function syncFilterToken(selected) {
    const box = document.querySelector(".Root__nav-bar .x-filterBox-filterInputContainer");
    if (!box) return;
    let token = box.querySelector(":scope > .gw-filter-token");
    const show = !!selected;
    if (!show) {
      if (token) { token.remove(); box.style.removeProperty("--gw-token-width"); }
      return;
    }
    if (!token) {
      token = document.createElement("button");
      token.className = "gw-filter-token";
      token.innerHTML = '<span class="gw-filter-token-label"></span><span class="gw-filter-token-clear" aria-hidden="true">×</span>';
      token.addEventListener("click", (e) => { e.preventDefault(); e.stopPropagation(); selectScope(null); });
      box.prepend(token);
    }
    const labelEl = token.querySelector(".gw-filter-token-label");
    if (labelEl.textContent !== selected) {
      labelEl.textContent = selected;
      token.setAttribute("aria-label", `Remove filter: ${selected}`);
      token.title = "Show everything";
    }
    box.style.setProperty("--gw-token-width", `${token.offsetWidth}px`);
  }

  function addLibraryControls() {
    const header = document.querySelector(".Root__nav-bar .main-yourLibraryX-rootListHeader");
    if (!root.classList.contains("gw-libraryheader-mac") || !header) return;
    const list = document.querySelector(".Root__nav-bar .main-yourLibraryX-libraryItemContainer > div");
    if (list && !list.dataset.gwEdge) {
      list.dataset.gwEdge = "1";
      const sync = () => {
        list.parentElement.toggleAttribute("data-gw-scrolled", list.scrollTop > 2);
        root.toggleAttribute("data-gw-library-under", list.scrollTop + list.clientHeight < list.scrollHeight - 2);
      };
      new ResizeObserver(sync).observe(list);
      list.addEventListener("scroll", sync, { passive: true });
      sync();
    }
    const row = header.firstElementChild;
    const sort = row?.querySelector("button[aria-controls=sort-and-view-picker]");
    const { scopes, selected } = readScopes();
    // The filter button shares a capsule with New Playlist in the strip above the search field.
    const create = document.querySelector(".Root__nav-bar .main-yourLibraryX-headerContent button[aria-label=Create]");
    let filter = document.querySelector(".Root__nav-bar .gw-library-filter");
    if (create && sort && (!filter || filter.nextElementSibling !== create)) {
      if (!filter) {
        filter = document.createElement("button");
        filter.className = "gw-library-filter";
        filter.innerHTML = FILTER_GLYPH;
        filter.addEventListener("click", () => (document.querySelector(".gw-scope-menu") ? closeScopeMenu() : openScopeMenu(filter)));
      }
      create.before(filter);
    }
    if (filter) {
      filter.toggleAttribute("data-active", !!selected);
      const label = `Showing ${selected || "everything"}, sorted by ${sort.textContent.trim() || "Recents"}`;
      if (filter.getAttribute("aria-label") !== label) filter.setAttribute("aria-label", label);
    }
    syncFilterToken(selected);
  }

  // One toolbar button shows and hides the right panel, like an inspector toggle: at the toolbar's
  // trailing edge while the panel is closed (its rail is hidden, user.css), and at the leading edge of
  // the panel's own strip while it is open, opposite Friend Activity.
  // Panel views' title bars fill in as their content scrolls, driven by a scroll timeline.
  function tagPanelBars() {
    for (const aside of document.querySelectorAll(".Root__right-sidebar-expanded aside")) {
      // Spotify replaces the bar as the view re-renders, so look again whenever it's gone.
      if (!aside.querySelector("[data-gw-panel-bar]")) {
        const bar = [...aside.querySelectorAll("div")].find((e) => /scroll/.test(getComputedStyle(e).animationTimeline));
        bar?.setAttribute("data-gw-panel-bar", "");
      }
      if (!aside.hasAttribute("data-gw-bars")) {
        aside.setAttribute("data-gw-bars", "");
        aside.addEventListener("scroll", (e) => {
          aside.querySelector("[data-gw-panel-bar]")?.toggleAttribute("data-gw-scrolled", e.target.scrollTop > 2);
        }, { capture: true, passive: true });
      }
    }
  }

  // Light and dark button (Settings > Theme): picks the opposite of what's showing, as a fixed choice.
  function syncAppearanceButton() {
    const button = document.querySelector(".gw-appearance-button");
    const label = root.classList.contains(LIGHT_CLASS) ? "Switch to dark mode" : "Switch to light mode";
    if (button && button.getAttribute("aria-label") !== label) button.setAttribute("aria-label", label);
  }
  function addAppearanceButton(bar) {
    const button = document.createElement("button");
    button.className = "gw-appearance-button encore-internal-color-text-subdued";
    button.innerHTML = '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true"><circle cx="8" cy="8" r="6.35" fill="none" stroke="currentColor" stroke-width="1.3"/><path d="M8 1.65a6.35 6.35 0 0 0 0 12.7z" fill="currentColor"/></svg>';
    button.addEventListener("click", () => {
      localStorage.setItem(APPEARANCE, root.classList.contains(LIGHT_CLASS) ? "dark" : "light");
      applyAppearance();
    });
    bar.append(button);
    syncAppearanceButton();
  }

  function addPanelButton() {
    const bar = document.querySelector(".main-actionButtons");
    if (!bar) return;
    let button = bar.querySelector(".gw-panel-button");
    if (!button) {
      button = document.createElement("button");
      button.className = "gw-panel-button encore-internal-color-text-subdued";
      button.innerHTML = '<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.3" aria-hidden="true"><rect x="1.65" y="2.65" width="12.7" height="10.7" rx="2.35"/><path d="M10 3v10"/></svg>';
      button.addEventListener("click", () => {
        const panel = document.querySelector(".Root__right-sidebar");
        const open = panel?.querySelector(".Root__right-sidebar-expanded");
        const target = open
          ? panel.querySelector(".Root__right-sidebar-expanded aside:not([data-gw-leaving]) :is(button[aria-label^='Hide'], button[aria-label='Close'])")
          : panel?.querySelector("button[aria-label='Show Now Playing view']");
        target?.click();
      });
      bar.append(button);
    }
    // The light and dark button goes last among the actions, before the panel button.
    if (!bar.querySelector(".gw-appearance-button")) addAppearanceButton(bar);
    const appearanceButton = bar.querySelector(".gw-appearance-button");
    if (appearanceButton.nextElementSibling !== button) button.before(appearanceButton);
    // What's New, Friend Activity and the rest join the Spicetify apps' capsule; user.css widens it by
    // one button per action showing.
    const actions = [...bar.children].filter((e) => e !== button && getComputedStyle(e).display !== "none").length;
    const grouped = actions > 0 && !!document.querySelector(".spicetify-sc-scroller > div");
    const root = document.documentElement;
    root.classList.toggle("gw-toolbar-grouped", grouped);
    if (root.style.getPropertyValue("--gw-actions") !== String(actions)) root.style.setProperty("--gw-actions", actions);
    const label = document.querySelector(".Root__right-sidebar-expanded") ? "Hide sidebar" : "Show Now Playing view";
    if (button.getAttribute("aria-label") !== label) {
      button.setAttribute("aria-label", label);
    }
    fitSearch();
  }

  // The search field is centered over the page, but in a narrow window that would put it over the
  // buttons by Home. Measure the free stretch between those and the buttons at the right; user.css
  // keeps the field inside it, sliding it right and then narrowing it as the window shrinks.
  function fitSearch() {
    const root = document.documentElement;
    const nav = document.querySelector(".Root__globalNav");
    const field = nav?.querySelector(".main-globalNav-searchInputSection");
    if (!field || !root.classList.contains("gw-toolbar-mac")) return;
    const origin = (field.offsetParent || nav).getBoundingClientRect().left;
    const edges = (selector) => [...nav.querySelectorAll(selector)]
      .map((e) => e.getBoundingClientRect())
      .filter((r) => r.width > 0 && r.top < 60);
    const left = edges(".main-globalNav-historyButtons, .main-globalNav-searchContainer > button[aria-label=Home], .custom-navlinks-scrollable_container, .main-actionButtons > :not(.gw-panel-button)");
    // The panel button may be mid-slide; measure where it will come to rest.
    const panelButton = nav.querySelector(".gw-panel-button");
    const right = edges("[data-testid=user-widget-link]");
    if (panelButton?.offsetWidth) {
      const r = panelButton.getBoundingClientRect();
      const moved = parseFloat(getComputedStyle(panelButton).translate) || 0;
      const shift = parseFloat(root.style.getPropertyValue("--gw-panel-shift")) || 0;
      if (r.top < 60) right.push({ left: r.left - moved - shift });
    }
    if (!left.length) return;
    const from = Math.round(Math.max(...left.map((r) => r.right)) - origin + 12);
    const to = Math.round((right.length ? Math.min(...right.map((r) => r.left)) : nav.getBoundingClientRect().right - 14) - origin - 12);
    for (const [name, value] of [["--gw-search-from", from], ["--gw-search-to", to]]) {
      if (root.style.getPropertyValue(name) !== `${value}px`) root.style.setProperty(name, `${value}px`);
    }
  }

  function watchShortcuts() {
    addEventListener("keydown", (e) => {
      if (!loadFilters().macshortcuts || !e.metaKey || e.altKey || e.shiftKey) return;
      const history = Spicetify.Platform.History;
      let act = null;
      if (!e.ctrlKey && e.code === "BracketLeft") act = () => history.goBack();
      else if (!e.ctrlKey && e.code === "BracketRight") act = () => history.goForward();
      else if (e.ctrlKey && e.code === "KeyS") {
        act = () => document.querySelector(".Root__nav-bar :is(button[aria-label='Collapse Your Library'], button[aria-label='Open Your Library'])")?.click();
      }
      if (!act) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      act();
    }, true);
  }

  // When the All chip is hidden, Home opens on Music and stays there.
  let musicSelectedAt = 0;
  function selectMusic() {
    const on = loadFilters();
    if (!on.podcasts || !on.audiobooks || Date.now() - musicSelectedAt < 1000) return;
    const chips = [...document.querySelectorAll(".Root__main-view .e-101111-legacy-chip")];
    const all = chips.find((c) => c.dataset.gwKind === "all");
    const music = chips.find((c) => c.textContent.trim() === "Music");
    if (all?.getAttribute("aria-checked") !== "true" || !music) return;
    musicSelectedAt = Date.now();
    music.click();
  }

  // Built from clones of Spotify's own section and switch so it matches the page around it.
  // Window frame follows light and dark mode: Glasswork Helper edits Spotify's app for it, so each change first explains what happens.
  const fetchWindow = () => fetch(`${ENDPOINT}/window`).then((r) => r.json()).catch(() => null);
  const postHelper = (path) => fetch(`${ENDPOINT}/${path}`, { method: "POST" }).catch(() => {});
  const fetchIcon = () => fetch(`${ENDPOINT}/icon`).then((r) => r.json()).catch(() => null);
  const ICON_DETAIL = "Replaces Spotify's icon in the Dock and Finder with Glasswork's, which has light and dark versions. Turn it off to get Spotify's icon back.";
  const BLOCKED = {
    title: "macOS blocked Glasswork Helper",
    body: ["Glasswork Helper needs permission to modify apps. Turn on Glasswork Helper in System Settings > Privacy & Security > App Management, then try again."],
    buttons: [{ label: "OK", value: "ok" }, { label: "Open App Management", value: "open", primary: true }],
  };
  const WINDOW_DETAIL = "Spotify's window frame and traffic-light buttons switch between light and dark with macOS, instead of always staying dark. Changes the Spotify app on this Mac.";
  const WINDOW_ON = {
    title: "Let Spotify's window frame follow light and dark mode?",
    body: [
      "Spotify always draws its window frame and buttons dark, even in light mode. Glasswork Helper can change one setting inside the Spotify app so they follow macOS's light and dark mode, like other apps.",
      "When you continue:",
      [
        "Spotify quits and reopens.",
        "Glasswork Helper edits the Spotify app, then signs it again on this Mac. macOS won't open an edited app without a new signature.",
      ],
      "macOS may ask you to:",
      [
        "Allow Glasswork Helper to modify apps. If it's blocked, turn on Glasswork Helper in System Settings > Privacy & Security > App Management, then turn this setting on again.",
        "Let Spotify use your keychain the next time it opens. Enter your Mac password and click Always Allow.",
      ],
      "After Spotify updates itself, Glasswork Helper makes the change again. To undo it, turn this setting off.",
    ],
    buttons: [{ label: "Cancel", value: "cancel" }, { label: "Continue", value: "continue", primary: true }],
  };
  const WINDOW_OFF = {
    title: "Stop following light and dark mode?",
    body: [
      "Spotify quits and reopens with its window frame always dark again. Glasswork Helper undoes its edit and signs Spotify again on this Mac.",
      "Spotify keeps that signature until it updates or you reinstall it.",
    ],
    buttons: [{ label: "Cancel", value: "cancel" }, { label: "Turn Off", value: "continue", primary: true }],
  };

  // A Mac alert as a modal <dialog>; resolves with the chosen button's value, or "" for Escape.
  function showAlert({ title, body, buttons }) {
    return new Promise((resolve) => {
      const dialog = document.createElement("dialog");
      dialog.className = "gw-alert";
      const heading = document.createElement("h2");
      heading.textContent = title;
      dialog.append(heading);
      for (const part of body) {
        if (Array.isArray(part)) {
          const list = document.createElement("ul");
          for (const text of part) list.append(Object.assign(document.createElement("li"), { textContent: text }));
          dialog.append(list);
        } else {
          dialog.append(Object.assign(document.createElement("p"), { textContent: part }));
        }
      }
      const row = document.createElement("div");
      row.className = "gw-alert-buttons";
      for (const { label, value, primary } of buttons) {
        const button = document.createElement("button");
        button.textContent = label;
        if (primary) button.className = "gw-alert-primary";
        button.addEventListener("click", () => dialog.close(value));
        row.append(button);
      }
      dialog.append(row);
      dialog.addEventListener("close", () => { dialog.remove(); resolve(dialog.returnValue); });
      document.body.append(dialog);
      dialog.showModal();
      row.querySelector(".gw-alert-primary")?.focus();
    });
  }

  // A change that failed (usually macOS blocking App Management) is reported once, after Spotify reopens.
  function reportWindowError() {
    fetchWindow().then((state) => {
      if (!state?.error) return;
      postHelper("window/dismiss");
      const blocked = state.error === "permission";
      showAlert({
        title: "Glasswork Helper couldn't change Spotify",
        body: [blocked
          ? "macOS blocked Glasswork Helper from modifying apps. Turn on Glasswork Helper in System Settings > Privacy & Security > App Management, then turn on Window frame follows light and dark mode again in Settings > Theme."
          : `The change didn't go through (${state.error}), so Spotify is as it was.`],
        buttons: blocked
          ? [{ label: "OK", value: "ok" }, { label: "Open App Management", value: "open", primary: true }]
          : [{ label: "OK", value: "ok", primary: true }],
      }).then((answer) => { if (answer === "open") postHelper("open-app-management"); });
    });
  }

  function addSettings() {
    const page = document.querySelector("[data-testid=settings-page]");
    if (!page || page.querySelector("#gw-settings")) return;
    const input = page.querySelector("[data-settings-row] input[type=checkbox]");
    const templateRow = input?.closest("[data-settings-row]");
    const templateSection = templateRow?.closest("[data-testid=settings-page] > div");
    const heading = templateSection?.querySelector("h2");
    if (!templateRow || !heading) return;
    const section = templateSection.cloneNode(false);
    section.id = "gw-settings";
    const title = heading.cloneNode(false);
    title.textContent = "Theme";
    section.append(title);
    const selectRow = page.querySelector("[data-settings-row] select")?.closest("[data-settings-row]");
    const pickers = {
      appearance: {
        label: "Appearance",
        options: [
          ["auto", systemMode || !scheme.matches ? "Automatic" : "Automatic (needs Glasswork Helper)"],
          ["light", "Light"],
          ["dark", "Dark"],
        ],
        value: appearance,
        set: (value) => { localStorage.setItem(APPEARANCE, value); applyAppearance(); },
      },
    };
    for (const [key, { label, options, details }] of Object.entries(LOOKS)) {
      pickers[key] = {
        label, options, details,
        value: () => look(key),
        set: (value) => {
          localStorage.setItem(`gw:${key}`, value);
          applyLooks();
          // Style decides which options the section shows.
          if (key === "style") { section.remove(); addSettings(); }
        },
      };
    }
    const pickerRow = (key) => {
      if (!selectRow) return null;
      const picker = pickers[key];
      const row = selectRow.cloneNode(true);
      const name = row.querySelector("label");
      name.textContent = picker.label;
      name.id = `gw-${key}-label`;
      name.classList.replace("encore-internal-color-text-subdued", "encore-internal-color-text-base");
      const select = row.querySelector("select");
      select.id = `gw-${key}`;
      select.setAttribute("aria-labelledby", name.id);
      select.replaceChildren(...picker.options.map(([value, label]) => new Option(label, value)));
      select.value = picker.value();
      select.addEventListener("change", () => picker.set(select.value));
      if (picker.details) {
        const text = name.parentElement;
        text.className = templateRow.children[0].className;
        const detail = templateRow.children[0].children[1].cloneNode(false);
        detail.id = `gw-${key}-detail`;
        detail.textContent = picker.details[picker.value()];
        text.append(detail);
      }
      return row;
    };
    const on = loadFilters();
    const baseSwitch = (key, label, detail) => {
      const row = templateRow.cloneNode(true);
      const [text, control] = row.children;
      const [name, description] = text.children;
      [...text.children].slice(2).forEach((el) => el.remove());
      name.textContent = label;
      name.classList.replace("encore-internal-color-text-subdued", "encore-internal-color-text-base");
      name.id = `gw-filter-${key}-label`;
      description.textContent = detail;
      const box = control.querySelector("input");
      box.id = `gw-filter-${key}`;
      box.setAttribute("aria-labelledby", name.id);
      return { row, box, description };
    };
    const switchRow = (key) => {
      const { label, detail } = FILTERS.find((f) => f.key === key);
      const { row, box } = baseSwitch(key, label, detail);
      box.checked = !!on[key];
      box.addEventListener("change", () => {
        const next = storedFilters();
        next[key] = box.checked;
        localStorage.setItem(STORE, JSON.stringify(next));
        applyFilters();
      });
      return row;
    };
    const iconRow = () => {
      const { row, box, description } = baseSwitch("appicon", "App icon", ICON_DETAIL);
      box.checked = false;
      box.disabled = true;
      const sync = (changed) => fetchIcon().then((state) => {
        if (!state) {
          description.textContent = `${ICON_DETAIL} Needs Glasswork Helper, which the installer adds.`;
          return;
        }
        box.checked = state.enabled;
        box.disabled = !state.available;
        description.textContent = state.available ? ICON_DETAIL : `${ICON_DETAIL} Reinstall Glasswork Helper to add the icon.`;
        if (changed && state.error === "permission") showAlert(BLOCKED).then((answer) => { if (answer === "open") postHelper("open-app-management"); });
      });
      sync();
      box.addEventListener("change", async () => {
        box.disabled = true;
        await postHelper(`icon/${box.checked ? "on" : "off"}`);
        setTimeout(() => sync(true), 1500);
      });
      return row;
    };
    const windowRow = () => {
      const { row, box, description } = baseSwitch("lightwindow", "Window frame follows light and dark mode", WINDOW_DETAIL);
      box.checked = false;
      box.disabled = true;
      const sync = () => fetchWindow().then((state) => {
        if (!state) {
          description.textContent = `${WINDOW_DETAIL} Needs Glasswork Helper, which the installer adds.`;
          return;
        }
        box.checked = state.enabled;
        box.disabled = state.working;
        description.textContent = state.working ? "Changing Spotify…" : WINDOW_DETAIL;
      });
      sync();
      box.addEventListener("change", async () => {
        const on = box.checked;
        box.checked = !on;
        if (await showAlert(on ? WINDOW_ON : WINDOW_OFF) !== "continue") return;
        box.checked = on;
        box.disabled = true;
        description.textContent = "Spotify quits and reopens to make the change…";
        await postHelper(`window/${on ? "on" : "off"}`);
        // If nothing needed changing, Spotify stays open; show the settled state.
        setTimeout(sync, 4000);
      });
      return row;
    };
    for (const group of GROUPS) {
      if (!group.title) {
        for (const key of group.items) { const row = pickerRow(key); if (row) section.append(row); }
        continue;
      }
      const subheading = document.createElement("h3");
      subheading.className = "e-101111-text encore-text-body-small-bold encore-internal-color-text-subdued gw-settings-group";
      subheading.textContent = group.title;
      section.append(subheading);
      for (const key of group.items) {
        if ((LOOKS[key] || FILTERS.find((f) => f.key === key))?.mac && look("style") !== "mac") continue;
        const row = key === "lightwindow" ? windowRow() : key === "appicon" ? iconRow() : pickers[key] ? pickerRow(key) : switchRow(key);
        if (row) section.append(row);
      }
    }
    if (VERSION !== "dev") {
      const windows = /Windows/.test(navigator.userAgent);
      const how = windows
        ? "run the install line from the README again in PowerShell"
        : "run zsh ~/Library/Application\\ Support/Glasswork/app/update.sh in Terminal";
      const status = latestRelease
        ? UPDATES === "auto"
          ? `Version ${latestRelease} is out. It installs on its own and loads the next time Spotify opens.`
          : `Version ${latestRelease} is available. To update, ${how}.`
        : UPDATES === "auto"
          ? "Up to date. New versions install on their own."
          : `Up to date. Updates don't install on their own; to update later, ${how}.`;
      const subheading = document.createElement("h3");
      subheading.className = "e-101111-text encore-text-body-small-bold encore-internal-color-text-subdued gw-settings-group";
      subheading.textContent = "Updates";
      const { row } = baseSwitch("version", `Glasswork ${VERSION}`, status);
      row.children[1].style.visibility = "hidden";
      section.append(subheading, row);
    }
    const display = [...page.querySelectorAll(":scope > div > h2")].find((h) => h.textContent.trim() === "Display");
    (display ? display.parentElement : templateSection).after(section);
  }

  // Script installs only: says when an update has loaded, and when one is out that won't install on its own.
  const RELEASES = "https://api.github.com/repos/brandons/glasswork/releases/latest";
  let latestRelease = null;
  const newer = (a, b) => {
    const parts = (v) => v.replace(/^v/, "").split(".").map((n) => parseInt(n, 10) || 0);
    const [x, y] = [parts(a), parts(b)];
    for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
    return false;
  };
  async function checkForUpdates() {
    if (VERSION === "dev") return;
    const seen = localStorage.getItem("gw:version");
    localStorage.setItem("gw:version", VERSION);
    if (seen && seen !== VERSION) Spicetify.showNotification(`Glasswork updated to ${VERSION}`);
    let cached = {};
    try { cached = JSON.parse(localStorage.getItem("gw:latest")) || {}; } catch {}
    if (!cached.tag || Date.now() - cached.at > 12 * 3600e3) {
      try {
        const response = await fetch(RELEASES);
        if (response.ok) {
          cached = { tag: (await response.json()).tag_name, at: Date.now() };
          localStorage.setItem("gw:latest", JSON.stringify(cached));
        }
      } catch {}
    }
    if (!cached.tag || !newer(cached.tag, VERSION)) return;
    latestRelease = cached.tag;
    if (UPDATES === "manual" && localStorage.getItem("gw:notified") !== latestRelease) {
      localStorage.setItem("gw:notified", latestRelease);
      Spicetify.showNotification(`Glasswork ${latestRelease} is available. Settings > Theme shows how to update.`);
    }
  }

  function watchPages() {
    let pending = 0;
    new MutationObserver(() => {
      if (pending) return;
      pending = setTimeout(() => { pending = 0; tagHome(); tagNowPlaying(); tagSocial(); syncSearchPlaceholder(); watchSidebar(); placeAccount(); watchPanel(); syncPageBar(); syncLens(); syncLyricsButton(); renderLyrics(); expandLyricsCard(); addPanelButton(); tagPanelBars(); addLibraryControls(); addSettings(); }, 50);
    }).observe(document.body, { childList: true, subtree: true });
  }

  // The window is always dark to macOS, so its inactive traffic lights are faint outlines meant for a
  // dark frame. In light mode, solid gray dots sit underneath; the active lights are opaque and cover them.
  function addTrafficLightBacking() {
    const backing = document.createElement("div");
    backing.id = "gw-traffic-lights";
    backing.innerHTML = "<span></span><span></span><span></span>";
    document.body.append(backing);
    const fit = () => root.classList.toggle("gw-fullscreen", innerHeight >= screen.height);
    addEventListener("resize", fit);
    fit();
  }

  (function start() {
    if (!document.head || !document.body || !installTokens()) return setTimeout(start, 100);
    watchStylesheets();
    migrateSettings();
    applyLooks();
    applyAppearance();
    watchPages();
    watchShuffle();
    watchQueries();
    watchHover();
    watchLyricsButton();
    watchShortcuts();
    Spicetify.Player.addEventListener("songchange", loadLyrics);
    addTrafficLightBacking();
    watchMiniPlayer();
    connect();
    reportWindowError();
    setTimeout(checkForUpdates, 5000);
  })();
})();

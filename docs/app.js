(() => {
  const liveStatus = document.getElementById("live-status");

  function announce(message) {
    if (!liveStatus) return;
    liveStatus.textContent = "";
    requestAnimationFrame(() => {
      liveStatus.textContent = message;
    });
  }

  /* ------------------------------------------------------------------------
     1. Two-state Theme Toggle (respects system default, syncs across tabs)
     ------------------------------------------------------------------------ */
  const colorMeta = document.querySelector('meta[name="color-scheme"]');
  const themeBtn = document.getElementById("theme-toggle");
  const darkMedia = window.matchMedia("(prefers-color-scheme: dark)");

  function getSystemScheme() {
    return darkMedia.matches ? "dark" : "light";
  }

  function getStoredScheme() {
    try {
      const value = localStorage.getItem("color-scheme");
      return value === "light" || value === "dark" ? value : null;
    } catch {
      return null;
    }
  }

  function applyMetaScheme(scheme) {
    if (colorMeta) {
      colorMeta.content = scheme ?? "light dark";
    }
  }

  if (themeBtn) {
    themeBtn.addEventListener("click", () => {
      const system = getSystemScheme();
      const forced = colorMeta?.content;
      const currentRendered = forced === "light" || forced === "dark" ? forced : system;
      const target = currentRendered === "dark" ? "light" : "dark";

      if (target === system) {
        try {
          localStorage.removeItem("color-scheme");
        } catch {}
        applyMetaScheme(null);
      } else {
        try {
          localStorage.setItem("color-scheme", target);
        } catch {}
        applyMetaScheme(target);
      }
      announce(`Switched to ${target} theme`);
    });
  }

  window.addEventListener("storage", (event) => {
    if (event.key === "color-scheme") {
      applyMetaScheme(getStoredScheme());
    }
  });

  /* ------------------------------------------------------------------------
     2. Floating HUD Demo (with accessible Pause/Play control)
     ------------------------------------------------------------------------ */
  const hudSamples = [
    {
      lang: "English",
      code: "en",
      time: "00:04",
      committed: "Press Option Space in any macOS app to dictate locally —",
      tail: " auto-pastes and restores your clipboard…",
    },
    {
      lang: "Spanish",
      code: "es",
      time: "00:07",
      committed: "Todo funciona sin conexión en tu MacBook con solo",
      tail: " ciento veinte megabytes de memoria…",
    },
    {
      lang: "Hindi",
      code: "hi",
      time: "00:05",
      committed: "तेज़ और पूरी तरह ऑफ़लाइन स्पीच-टू-टेक्स्ट —",
      tail: " आपकी आवाज़ कभी मैक से बाहर नहीं जाती…",
    },
    {
      lang: "Japanese",
      code: "ja",
      time: "00:06",
      committed: "Apple Silicon上でリアルタイムの約120倍の速さで",
      tail: " ローカル文字起こしを実行します…",
    },
  ];

  const hudDemo = document.getElementById("hud-demo");
  const hudLang = document.getElementById("hud-lang");
  const hudTimer = document.getElementById("hud-timer");
  const hudPreview = document.getElementById("hud-preview");
  const hudToggleBtn = document.getElementById("hud-toggle-btn");
  const hudNextBtn = document.getElementById("hud-next-btn");

  let hudIndex = 0;
  let hudPaused = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  let hudInterval = null;

  function renderHudSample(index) {
    const sample = hudSamples[index];
    if (!sample || !hudLang || !hudTimer || !hudPreview) return;
    hudLang.textContent = sample.lang;
    hudTimer.textContent = sample.time;
    hudPreview.lang = sample.code;
    hudPreview.innerHTML = "";
    const committed = document.createElement("span");
    committed.className = "hud-committed";
    committed.textContent = sample.committed;
    const tail = document.createElement("span");
    tail.className = "hud-tail";
    tail.textContent = sample.tail;
    hudPreview.append(committed, tail);
  }

  function syncHudPauseUI() {
    if (!hudDemo || !hudToggleBtn) return;
    hudDemo.classList.toggle("is-paused", hudPaused);
    hudToggleBtn.textContent = hudPaused ? "Play animation" : "Pause animation";
    if (hudPaused && hudInterval) {
      clearInterval(hudInterval);
      hudInterval = null;
    } else if (!hudPaused && !hudInterval) {
      hudInterval = setInterval(() => {
        hudIndex = (hudIndex + 1) % hudSamples.length;
        renderHudSample(hudIndex);
      }, 4500);
    }
  }

  if (hudToggleBtn) {
    hudToggleBtn.addEventListener("click", () => {
      hudPaused = !hudPaused;
      syncHudPauseUI();
    });
  }

  if (hudNextBtn) {
    hudNextBtn.addEventListener("click", () => {
      hudIndex = (hudIndex + 1) % hudSamples.length;
      renderHudSample(hudIndex);
      announce(`Showing ${hudSamples[hudIndex].lang} dictation example`);
    });
  }

  syncHudPauseUI();

  /* ------------------------------------------------------------------------
     3. Accessible Studio Workspace Tabs (roving tabindex + beforematch)
     ------------------------------------------------------------------------ */
  const tablist = document.querySelector(".studio-tablist");
  const tabs = Array.from(document.querySelectorAll('.studio-tablist [role="tab"]'));
  const panels = Array.from(document.querySelectorAll('.studio-panels > [role="tabpanel"]'));

  function selectTab(targetTab, moveFocus = false) {
    tabs.forEach((tab) => {
      const selected = tab === targetTab;
      tab.setAttribute("aria-selected", String(selected));
      tab.tabIndex = selected ? 0 : -1;
    });

    panels.forEach((panel) => {
      const matches = panel.getAttribute("aria-labelledby") === targetTab.id;
      if (matches) {
        panel.hidden = false;
        panel.tabIndex = 0;
      } else {
        panel.setAttribute("hidden", "until-found");
        panel.removeAttribute("tabindex");
      }
    });

    if (moveFocus) {
      targetTab.focus();
      targetTab.scrollIntoView({ block: "nearest", inline: "nearest" });
    }
  }

  tabs.forEach((tab, index) => {
    tab.addEventListener("click", () => selectTab(tab, false));
    tab.addEventListener("keydown", (event) => {
      let nextIndex = null;
      if (event.key === "ArrowRight" || event.key === "ArrowDown") {
        nextIndex = (index + 1) % tabs.length;
      } else if (event.key === "ArrowLeft" || event.key === "ArrowUp") {
        nextIndex = (index - 1 + tabs.length) % tabs.length;
      } else if (event.key === "Home") {
        nextIndex = 0;
      } else if (event.key === "End") {
        nextIndex = tabs.length - 1;
      }
      if (nextIndex !== null) {
        event.preventDefault();
        selectTab(tabs[nextIndex], true);
      }
    });
  });

  // Sync tab selection if browser Find-in-Page matches inside hidden="until-found" panel
  panels.forEach((panel) => {
    panel.addEventListener("beforematch", () => {
      const tabId = panel.getAttribute("aria-labelledby");
      const matchingTab = tabs.find((t) => t.id === tabId);
      if (matchingTab) selectTab(matchingTab, false);
    });
  });

  /* ------------------------------------------------------------------------
     4. Clickable Word-Level Timestamps Demo (File Transcriber tab)
     ------------------------------------------------------------------------ */
  const wordTokens = document.getElementById("word-tokens");
  const mockPlayhead = document.getElementById("mock-playhead");
  const mockProgress = document.getElementById("mock-progress");

  if (wordTokens && mockPlayhead && mockProgress) {
    wordTokens.addEventListener("click", (event) => {
      const button = event.target.closest(".word-chip");
      if (!button) return;
      wordTokens.querySelectorAll(".word-chip").forEach((el) => {
        el.classList.toggle("word-chip--active", el === button);
      });
      mockPlayhead.textContent = button.dataset.time || "00:12.40";
      mockProgress.style.width = `${button.dataset.pct || 34}%`;
    });
  }

  /* ------------------------------------------------------------------------
     5. Interactive 37-Pack Language Explorer (from ModelCatalog.swift)
     ------------------------------------------------------------------------ */
  const PACKS = [
    { file: "en-ru-uk.tzf", name: "English, Russian, Ukrainian", codes: "en, ru, uk", size: 33.4, region: "Global & Slavic", starter: true },
    { file: "en-es-it-pt.tzf", name: "Spanish, Italian, Portuguese", codes: "es, it, pt", size: 32.2, region: "Western Europe" },
    { file: "fr-de.tzf", name: "French, German", codes: "fr, de", size: 32.3, region: "Western Europe" },
    { file: "el.tzf", name: "Greek", codes: "el", size: 34.2, region: "Western Europe" },
    { file: "nl-sv-no-da-is-af.tzf", name: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans", codes: "nl, sv, no, da, is, af", size: 36.5, region: "Germanic" },
    { file: "pl-cs-sk.tzf", name: "Polish, Czech, Slovak", codes: "pl, cs, sk", size: 31.8, region: "Central & Eastern Europe" },
    { file: "bg-sr-hr-bs-sl-mk.tzf", name: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian", codes: "bg, sr, hr, bs, sl, mk", size: 35.8, region: "Central & Eastern Europe" },
    { file: "hu-fi-et.tzf", name: "Hungarian, Finnish, Estonian", codes: "hu, fi, et", size: 36.2, region: "Central & Eastern Europe" },
    { file: "ro-sq.tzf", name: "Romanian, Albanian", codes: "ro, sq", size: 35.1, region: "Central & Eastern Europe" },
    { file: "lt-lv.tzf", name: "Lithuanian, Latvian", codes: "lt, lv", size: 35.1, region: "Central & Eastern Europe" },
    { file: "be.tzf", name: "Belarusian", codes: "be", size: 35.1, region: "Central & Eastern Europe" },
    { file: "ar.tzf", name: "Arabic (Standard + 11 dialects)", codes: "ar + 11 dialects", size: 31.3, region: "Middle East & North Africa" },
    { file: "he.tzf", name: "Hebrew", codes: "he", size: 36.1, region: "Middle East & North Africa" },
    { file: "fa.tzf", name: "Persian", codes: "fa", size: 35.8, region: "Middle East & North Africa" },
    { file: "tr-az.tzf", name: "Turkish, Azerbaijani", codes: "tr, az", size: 31.3, region: "Middle East & North Africa" },
    { file: "ku.tzf", name: "Kurdish (Kurmanji, Sorani)", codes: "ku-Kurmanji, ku-Sorani", size: 35.1, region: "Middle East & North Africa" },
    { file: "zh.tzf", name: "Chinese (Simplified, Traditional)", codes: "zh-Hans, zh-Hant", size: 37.2, region: "East Asia" },
    { file: "yue.tzf", name: "Cantonese", codes: "yue", size: 37.9, region: "East Asia" },
    { file: "ja.tzf", name: "Japanese (Standard, Hiragana, Katakana)", codes: "ja, ja-Hira, ja-Kana", size: 37.0, region: "East Asia" },
    { file: "ko.tzf", name: "Korean", codes: "ko", size: 36.0, region: "East Asia" },
    { file: "hi-mr-ur.tzf", name: "Hindi, Marathi, Urdu", codes: "hi, mr, ur", size: 31.8, region: "South Asia" },
    { file: "bn.tzf", name: "Bengali (Dedicated)", codes: "bn", size: 34.2, region: "South Asia" },
    { file: "gu-bn-pa-si-or-as.tzf", name: "Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese", codes: "gu, bn, pa, si, or, as", size: 36.5, region: "South Asia" },
    { file: "ta-te-kn-ml.tzf", name: "Tamil, Telugu, Kannada, Malayalam", codes: "ta, te, kn, ml", size: 37.0, region: "South Asia" },
    { file: "id-ms.tzf", name: "Indonesian, Malay", codes: "id, ms", size: 31.3, region: "Southeast Asia" },
    { file: "vi.tzf", name: "Vietnamese", codes: "vi", size: 35.1, region: "Southeast Asia" },
    { file: "th-lo.tzf", name: "Thai, Lao", codes: "th, lo", size: 35.1, region: "Southeast Asia" },
    { file: "my.tzf", name: "Burmese", codes: "my", size: 34.2, region: "Southeast Asia" },
    { file: "en-km.tzf", name: "Khmer", codes: "km", size: 30.1, region: "Southeast Asia" },
    { file: "uz.tzf", name: "Uzbek (Latin & Cyrillic)", codes: "uz-Latn, uz-Cyrl", size: 34.2, region: "Central Asia & Caucasus" },
    { file: "kk-ky.tzf", name: "Kazakh, Kyrgyz", codes: "kk, ky", size: 36.0, region: "Central Asia & Caucasus" },
    { file: "ka-hy.tzf", name: "Georgian, Armenian", codes: "ka, hy", size: 35.1, region: "Central Asia & Caucasus" },
    { file: "tt-ba.tzf", name: "Tatar, Bashkir", codes: "tt, ba", size: 36.0, region: "Central Asia & Caucasus" },
    { file: "mn.tzf", name: "Mongolian", codes: "mn", size: 35.0, region: "Central Asia & Caucasus" },
    { file: "tg.tzf", name: "Tajik", codes: "tg", size: 35.0, region: "Central Asia & Caucasus" },
    { file: "tk.tzf", name: "Turkmen", codes: "tk", size: 35.1, region: "Central Asia & Caucasus" },
    { file: "am.tzf", name: "Amharic", codes: "am", size: 35.0, region: "Africa" },
  ];

  const packGrid = document.getElementById("pack-grid");
  const packCount = document.getElementById("pack-count");
  const packSearch = document.getElementById("pack-search");
  const regionFilters = document.getElementById("region-filters");

  let activeRegion = "All";
  let searchQuery = "";

  const regions = ["All", ...Array.from(new Set(PACKS.map((p) => p.region)))];

  if (regionFilters) {
    regions.forEach((region) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "region-btn";
      btn.textContent = region === "All" ? `All (${PACKS.length})` : region;
      btn.setAttribute("aria-pressed", String(region === activeRegion));
      btn.addEventListener("click", () => {
        activeRegion = region;
        regionFilters.querySelectorAll(".region-btn").forEach((el) => {
          el.setAttribute("aria-pressed", String(el === btn));
        });
        renderPacks();
      });
      regionFilters.appendChild(btn);
    });
  }

  function renderPacks() {
    if (!packGrid || !packCount) return;
    const q = searchQuery.trim().toLowerCase();
    const filtered = PACKS.filter((pack) => {
      const matchesRegion = activeRegion === "All" || pack.region === activeRegion;
      if (!matchesRegion) return false;
      if (!q) return true;
      return (
        pack.name.toLowerCase().includes(q) ||
        pack.file.toLowerCase().includes(q) ||
        pack.codes.toLowerCase().includes(q) ||
        pack.region.toLowerCase().includes(q)
      );
    });

    packCount.textContent = `Showing ${filtered.length} of ${PACKS.length} packs`;
    packGrid.innerHTML = "";

    if (filtered.length === 0) {
      const empty = document.createElement("li");
      empty.className = "pack-empty";
      empty.textContent = `No language packs match “${searchQuery}”. Try searching by language name or ISO code.`;
      packGrid.appendChild(empty);
      return;
    }

    const fragment = document.createDocumentFragment();
    filtered.forEach((pack) => {
      const li = document.createElement("li");
      li.className = "pack-card";

      const top = document.createElement("div");
      top.className = "pack-top";

      const title = document.createElement("h3");
      title.className = "pack-name";
      title.textContent = pack.name;

      const size = document.createElement("span");
      size.className = "pack-size";
      size.textContent = `${pack.size.toFixed(1)} MB`;

      top.append(title, size);

      const meta = document.createElement("div");
      meta.className = "pack-meta";

      const fileCode = document.createElement("code");
      fileCode.textContent = pack.file;

      const regionSpan = document.createElement("span");
      regionSpan.textContent = pack.starter ? "Starter Pack" : pack.region;

      meta.append(fileCode, regionSpan);
      li.append(top, meta);
      fragment.appendChild(li);
    });
    packGrid.appendChild(fragment);
  }

  if (packSearch) {
    packSearch.addEventListener("input", (event) => {
      searchQuery = event.target.value;
      renderPacks();
    });
  }

  renderPacks();

  /* ------------------------------------------------------------------------
     6. Copy-to-Clipboard Buttons
     ------------------------------------------------------------------------ */
  document.querySelectorAll(".copy-btn").forEach((button) => {
    const original = button.textContent;
    button.addEventListener("click", async () => {
      const targetId = button.getAttribute("data-copy-target");
      const target = targetId ? document.getElementById(targetId) : null;
      if (!target) return;
      const text = target.textContent.trim();
      try {
        await navigator.clipboard.writeText(text);
        button.textContent = "Copied";
        announce("Command copied to clipboard");
      } catch {
        button.textContent = "Copy failed";
        announce("Could not copy automatically — please select and copy the command");
      }
      setTimeout(() => {
        button.textContent = original;
      }, 1800);
    });
  });
})();

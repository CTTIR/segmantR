(function () {
  const panel = document.querySelector(".sg-appearance");
  const mode = panel.querySelector("select");
  const custom = panel.querySelector("input");
  const choices = panel.querySelector(".sg-swatches");
  const root = document.documentElement;
  const system = window.matchMedia("(prefers-color-scheme: dark)");
  const key = "segmantR.appearance";
  const colours = {
    Coder: ["#1e7e34", "#48c76a"],
    Blue: ["#0040dd", "#409cff"],
    Indigo: ["#3634a3", "#7d7aff"],
    Purple: ["#8944ab", "#da8fff"],
    Pink: ["#d30f45", "#ff6482"],
    Red: ["#d70015", "#ff6961"],
    Orange: ["#c93400", "#ffb340"],
    Teal: ["#00788c", "#5de6ff"],
    Graphite: ["#5a5f66", "#a6acb3"]
  };

  let accent = "Coder";
  try {
    const saved = JSON.parse(localStorage.getItem(key)) || {};
    if (["light", "dark"].includes(saved.mode)) mode.value = saved.mode;
    if ([...Object.keys(colours), "Custom"].includes(saved.accent)) accent = saved.accent;
    if (/^#[0-9a-f]{6}$/i.test(saved.custom)) custom.value = saved.custom;
  } catch (_) { /* Private browsing may disable storage. */ }

  const buttons = Object.keys(colours).map(name => {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = name;
    button.addEventListener("click", () => { accent = name; save(); });
    choices.insertBefore(button, custom.parentElement);
    return button;
  });

  // Contrast of the custom fill against black and white in relative luminance.
  function luminance(hex) {
    return [1, 3, 5].reduce((sum, offset, i) => {
      const c = parseInt(hex.slice(offset, offset + 2), 16) / 255;
      const linear = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
      return sum + linear * [0.2126, 0.7152, 0.0722][i];
    }, 0);
  }

  function apply() {
    const dark = mode.value === "system" ? system.matches : mode.value === "dark";
    root.dataset.sgScheme = dark ? "dark" : "light";
    const fill = accent === "Custom" ? custom.value : colours[accent][Number(dark)];
    const l = luminance(fill);
    const black = accent === "Custom" ? (l + 0.05) ** 2 > 0.0525 : dark;
    root.style.setProperty("--sg-accent", fill);
    root.style.setProperty("--sg-on-accent", black ? "black" : "white");
    // Reserve low-contrast custom colours for fills and swatches.
    const contrast = dark ? (l + 0.05) / 0.0616 : 1.05 / (l + 0.05);
    root.style.setProperty("--sg-tint", contrast >= 4.5 ? fill : "var(--sg-text)");
    for (const button of buttons) {
      button.style.setProperty("--swatch", colours[button.textContent][Number(dark)]);
      button.setAttribute("aria-pressed", String(button.textContent === accent));
    }
    custom.parentElement.style.setProperty("--swatch", custom.value);
    custom.parentElement.classList.toggle("sg-selected", accent === "Custom");
    custom.setAttribute("aria-label", accent === "Custom" ? "Custom, selected" : "Custom");
  }

  function save() {
    apply();
    try {
      localStorage.setItem(key, JSON.stringify({mode: mode.value, accent, custom: custom.value}));
    } catch (_) { /* Use the current tab only. */ }
  }

  mode.addEventListener("change", save);
  custom.addEventListener("input", () => { accent = "Custom"; save(); });
  system.addEventListener("change", apply);
  panel.addEventListener("keydown", event => {
    if (event.key === "Escape" && panel.open) {
      panel.open = false;
      panel.querySelector("summary").focus();
    }
  });
  panel.addEventListener("focusout", event => {
    if (event.relatedTarget && !panel.contains(event.relatedTarget)) panel.open = false;
  });
  document.addEventListener("click", event => {
    if (!panel.contains(event.target)) panel.open = false;
  });
  // Highlight the next action without enabling or disabling server operations.
  $(document).on("shiny:value", event => {
    if (event.name === "has_image") root.classList.toggle("sg-loaded", event.value);
    if (event.name === "has_candidate") root.classList.toggle("sg-staged", event.value);
  });
  apply();
}());

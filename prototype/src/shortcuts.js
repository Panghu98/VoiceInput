const keyAliases = {
  " ": "Space",
  Spacebar: "Space",
  Escape: "Esc",
  ArrowUp: "↑",
  ArrowDown: "↓",
  ArrowLeft: "←",
  ArrowRight: "→",
};

const shortcutModifierKeys = new Set(["Control", "Alt", "Meta", "Shift"]);

export function normalizeShortcut(event) {
  const rawKey = keyAliases[event.key] ?? event.key;
  if (!rawKey || shortcutModifierKeys.has(rawKey)) return "";

  const parts = [];
  if (event.ctrlKey) parts.push("Control");
  if (event.altKey) parts.push("Option");
  if (event.shiftKey) parts.push("Shift");
  if (event.metaKey) parts.push("Command");
  parts.push(rawKey.length === 1 ? rawKey.toUpperCase() : rawKey);
  return parts.join(" + ");
}

export function matchesShortcut(event, shortcut) {
  return normalizeShortcut(event) === shortcut;
}


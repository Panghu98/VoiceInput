import assert from "node:assert/strict";
import test from "node:test";
import { normalizeShortcut, matchesShortcut } from "../src/shortcuts.js";

test("normalizes every supported key alias", () => {
  for (const [key, expected] of [
    [" ", "Space"], ["Spacebar", "Space"], ["Escape", "Esc"],
    ["ArrowUp", "↑"], ["ArrowDown", "↓"], ["ArrowLeft", "←"], ["ArrowRight", "→"],
  ]) assert.equal(normalizeShortcut({ key }), expected);
});

test("keeps modifier order for all combinations", () => {
  const names = ["Control", "Option", "Shift", "Command"];
  const properties = ["ctrlKey", "altKey", "shiftKey", "metaKey"];
  for (let mask = 0; mask < 16; mask += 1) {
    const event = { key: "k" };
    const expected = [];
    properties.forEach((property, index) => {
      event[property] = Boolean(mask & (1 << index));
      if (event[property]) expected.push(names[index]);
    });
    assert.equal(normalizeShortcut(event), [...expected, "K"].join(" + "));
  }
});

test("ignores a modifier without a primary key", () => {
  for (const key of [undefined, "", "Control", "Alt", "Meta", "Shift"]) {
    assert.equal(normalizeShortcut({ key, ctrlKey: true }), "");
  }
});

test("preserves function keys, punctuation and non-Latin keys", () => {
  for (const key of ["Fn", "F12", "Enter", "中", "1", "."]) {
    assert.equal(normalizeShortcut({ key }), key);
  }
  assert.equal(normalizeShortcut({ key: "a" }), "A");
  assert.equal(normalizeShortcut({ key: "A" }), "A");
});

test("matches the saved shortcut and rejects a different key or modifier", () => {
  const event = { key: " ", ctrlKey: true, shiftKey: true };
  assert.equal(matchesShortcut(event, "Control + Shift + Space"), true);
  assert.equal(matchesShortcut(event, "Control + Space"), false);
  assert.equal(matchesShortcut({ ...event, key: "k" }, "Control + Shift + Space"), false);
  assert.equal(matchesShortcut({}, "Fn"), false);
});

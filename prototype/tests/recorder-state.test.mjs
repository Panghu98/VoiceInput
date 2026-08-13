import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const appSource = await readFile(new URL("../src/App.jsx", import.meta.url), "utf8");
const styleSource = await readFile(new URL("../src/styles.css", import.meta.url), "utf8");
const recorderSource = appSource.slice(
  appSource.indexOf("function RecorderCapsule"),
  appSource.indexOf("export function App"),
);

test("录音胶囊不暴露轻量改写过程状态", () => {
  assert.doesNotMatch(appSource, /正在轻量改写/);
  assert.doesNotMatch(appSource, /rewriting:/);
  assert.doesNotMatch(appSource, /setRecorderState\("rewriting"\)/);
});

test("录音结束后仍保留统一处理和成功状态", () => {
  assert.match(appSource, /recognizing:/);
  assert.match(appSource, /success:/);
  assert.match(appSource, /setRecorderState\("recognizing"\)/);
  assert.match(appSource, /setRecorderState\("success"\)/);
});

test("录音态没有独立退出按钮并使用简洁波形面板", () => {
  assert.doesNotMatch(appSource, /recorder-cancel/);
  assert.doesNotMatch(appSource, /aria-label="取消录音"/);
  assert.match(appSource, /recording-waveform/);
  assert.match(appSource, /松开.*shortcut.*结束/);
  assert.match(appSource, /Esc.*取消/);
  assert.match(styleSource, /\.recorder--recording/);
  assert.match(styleSource, /\.recording-waveform/);
});

test("录音面板占用面积缩至上一版的四分之一", () => {
  assert.match(styleSource, /width:\s*min\(410px,/);
  assert.match(styleSource, /min-height:\s*89px/);
  assert.doesNotMatch(styleSource, /width:\s*min\(820px,/);
  assert.doesNotMatch(styleSource, /min-height:\s*178px/);
});

test("待命监听处理成功和取消共用同一录音面板", () => {
  assert.doesNotMatch(appSource, /if \(state === "recording"\)/);
  assert.match(appSource, /recorder-surface/);
  assert.match(appSource, /recorder-main/);
  assert.match(appSource, /recorder-footer/);
  assert.doesNotMatch(styleSource, /background:\s*rgba\(23,23,25/);
});

test("录音面板不展示模型配置或模型链路", () => {
  assert.doesNotMatch(recorderSource, /asrModel|rewriteModel/);
  assert.doesNotMatch(recorderSource, /千问|qwen|模型链路/);
  assert.doesNotMatch(recorderSource, /recorder-model-route/);
  assert.doesNotMatch(appSource, /<RecorderCapsule[\s\S]*?asrModel=/);
  assert.doesNotMatch(appSource, /<RecorderCapsule[\s\S]*?rewriteModel=/);
  assert.match(recorderSource, /随时可以开始/);
  assert.match(recorderSource, /请稍候/);
});

test("设置页提供独立的 ASR 与改写模型配置", () => {
  assert.match(appSource, /阶段 1 · ASR 模型/);
  assert.match(appSource, /阶段 2 · 改写模型/);
  assert.match(appSource, /aria-label="ASR 模型"/);
  assert.match(appSource, /aria-label="改写模型"/);
  assert.match(appSource, /qwen3-asr-flash-realtime/);
  assert.match(appSource, /qwen-plus/);
  assert.match(appSource, /保存模型配置/);
  assert.match(appSource, /模型配置已保存，下次输入生效/);
});

test("设置页支持录制快捷键和切换触发方式", () => {
  assert.match(appSource, /function ShortcutDialog/);
  assert.match(appSource, /设置录音快捷键/);
  assert.match(appSource, /请按下新的快捷键/);
  assert.match(appSource, /保存快捷键/);
  assert.match(appSource, /快捷键已保存，下次输入生效/);
  assert.match(appSource, /更改快捷键/);
  assert.match(appSource, /aria-label="触发方式"/);
  assert.match(appSource, /按住说话/);
  assert.match(appSource, /按键切换/);
  assert.match(styleSource, /\.shortcut-capture/);
});

test("当前快捷键同步到主页和录音浮层并驱动录音", () => {
  assert.match(appSource, /useState\("Fn"\)/);
  assert.match(appSource, /normalizeShortcut/);
  assert.match(appSource, /matchesShortcut/);
  assert.match(appSource, /Control \+ Shift \+ Space/);
  assert.match(appSource, /<HomePage[^>]*shortcut=/);
  assert.match(appSource, /<RecorderCapsule[\s\S]*?shortcut=/);
  assert.match(recorderSource, /shortcut/);
  assert.doesNotMatch(recorderSource, /<kbd>Fn<\/kbd>/);
  assert.match(appSource, /shortcutMode === "hold"/);
  assert.match(appSource, /shortcutMode === "toggle"/);
});

test("输入完成后生成新的历史结果并刷新时间", () => {
  assert.match(appSource, /const \[historyResult, setHistoryResult\]/);
  assert.match(appSource, /setHistoryResult\(/);
  assert.match(appSource, /completedAt: new Date\(\)/);
  assert.match(appSource, /<HistoryPage[\s\S]*?result=\{historyResult\}/);
  assert.doesNotMatch(appSource, /dateTime="2026-08-02T10:42:00\+08:00"/);
});

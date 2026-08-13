import { useEffect, useMemo, useRef, useState } from "react";
import {
  ArrowCounterClockwise,
  ArrowRight,
  BookOpenText,
  CaretDown,
  Check,
  CheckCircle,
  ClockCounterClockwise,
  Cloud,
  CloudArrowUp,
  Copy,
  GearSix,
  House,
  Keyboard,
  Microphone,
  Plus,
  ShieldCheck,
  SlidersHorizontal,
  Sparkle,
  SpinnerGap,
  Trash,
  Waveform,
  X,
} from "@phosphor-icons/react";

const navItems = [
  { id: "home", label: "主页", icon: House },
  { id: "modes", label: "模式", icon: SlidersHorizontal },
  { id: "dictionary", label: "词典", icon: BookOpenText },
  { id: "settings", label: "设置", icon: GearSix },
  { id: "history", label: "历史", icon: ClockCounterClockwise },
];

const asrModelOptions = [
  { value: "qwen3-asr-flash-realtime", label: "千问 3 ASR 实时", shortLabel: "千问 3 ASR" },
  { value: "paraformer-realtime-v2", label: "Paraformer Realtime v2", shortLabel: "Paraformer v2" },
  { value: "fun-asr-realtime", label: "Fun-ASR 实时", shortLabel: "Fun-ASR" },
];

const rewriteModelOptions = [
  { value: "qwen-plus", label: "千问 Plus", shortLabel: "千问 Plus" },
  { value: "qwen-flash", label: "千问 Flash", shortLabel: "千问 Flash" },
];

const rewriteText =
  "我们先调研 AutoGLM、微信输入法和 Typeless，再完成一版 macOS 语音输入产品设计。首版优先接入云端模型，支持轻量改写和口头填充词清理，同时尽量保留原意。UI 采用 Superwhisper 式 macOS 原生交互，但不复制品牌元素。";

const rawPlainText =
  "嗯，我们先去调研一下 AutoGLM、微信输入法和 Typeless，然后呢，再去完成一版 macOS 语音输入法的产品设计。首版的话，先去支持云端模型，功能上支持轻量改写和一些口头填充词的清理，但是呢，还是要尽量保留原意。OK，开始设计原型稿，然后这个 UI 风格的话，我比较喜欢 Superwhisper，在交互风格上就尽量参考这个。第三种。";

const completedRewriteText = "最终输入已经写入历史页面，并会按照完整本地历史设置决定是否保存在本机。";
const completedRawText = "嗯，最终输入已经写入历史页面，然后呢，会按照完整本地历史设置决定是否保存在本机。";

function createHistoryResult({ rewrittenText, rawText, removedTokens }) {
  return {
    id: `${Date.now()}-${Math.random().toString(16).slice(2)}`,
    completedAt: new Date(),
    rewrittenText,
    rawText,
    removedTokens,
  };
}

function createDemoHistoryResult() {
  return createHistoryResult({
    rewrittenText: rewriteText,
    rawText: rawPlainText,
    removedTokens: ["嗯", "然后呢", "一些", "但是呢"],
  });
}

function createCompletedHistoryResult() {
  return createHistoryResult({
    rewrittenText: completedRewriteText,
    rawText: completedRawText,
    removedTokens: ["嗯", "然后呢"],
  });
}

function highlightedRawText(result) {
  const tokens = [...result.removedTokens].sort((left, right) => right.length - left.length);
  if (!tokens.length) return result.rawText;
  const matcher = new RegExp(`(${tokens.map((token) => token.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})`, "g");
  return result.rawText.split(matcher).map((part, index) => (
    tokens.includes(part) ? <mark key={`${part}-${index}`}>{part}</mark> : part
  ));
}

function formatDuration(totalSeconds) {
  const minutes = Math.floor(totalSeconds / 60)
    .toString()
    .padStart(2, "0");
  const seconds = (totalSeconds % 60).toString().padStart(2, "0");
  return `${minutes}:${seconds}`;
}

const shortcutModifierKeys = new Set(["Control", "Alt", "Meta", "Shift"]);

function normalizeShortcut(event) {
  const keyAliases = {
    " ": "Space",
    Spacebar: "Space",
    Escape: "Esc",
    ArrowUp: "↑",
    ArrowDown: "↓",
    ArrowLeft: "←",
    ArrowRight: "→",
  };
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

function matchesShortcut(event, shortcut) {
  return normalizeShortcut(event) === shortcut;
}

function StatusPill({ tone = "green", children, icon: Icon = CheckCircle }) {
  return (
    <div className={`status-pill status-pill--${tone}`}>
      <Icon size={16} weight="fill" aria-hidden="true" />
      <span>{children}</span>
    </div>
  );
}

function SectionHeader({ eyebrow, title, description }) {
  return (
    <header className="section-header">
      {eyebrow && <p className="eyebrow">{eyebrow}</p>}
      <h1>{title}</h1>
      {description && <p className="section-description">{description}</p>}
    </header>
  );
}

function HomePage({ onStart, shortcut, shortcutMode }) {
  const shortcutVerb = shortcutMode === "hold" ? "按住" : "按";
  return (
    <section className="page-shell">
      <SectionHeader
        eyebrow="准备就绪"
        title="说完，就写好了"
        description="声流在任何文本框中把自然口语整理成可直接使用的文字。"
      />
      <div className="home-hero surface-card">
        <div className="hero-icon"><Waveform size={28} weight="bold" /></div>
        <div>
          <h2>{shortcutVerb} {shortcut} 开始说话</h2>
          <p>当前模式为轻量改写。点击下方胶囊可在原型中模拟一次输入。</p>
        </div>
        <button className="primary-button" onClick={onStart}>
          <Microphone size={18} weight="fill" />
          开始试用
        </button>
      </div>
      <div className="stat-grid">
        <article className="stat-card">
          <ShieldCheck size={22} weight="duotone" />
          <span>数据边界</span>
          <strong>云端内容不留存</strong>
        </article>
        <article className="stat-card">
          <Sparkle size={22} weight="duotone" />
          <span>默认模式</span>
          <strong>轻量改写</strong>
        </article>
        <article className="stat-card">
          <Keyboard size={22} weight="duotone" />
          <span>快捷键</span>
          <strong>{shortcutVerb} {shortcut}</strong>
        </article>
      </div>
    </section>
  );
}

function ModesPage() {
  return (
    <section className="page-shell">
      <SectionHeader title="模式" description="决定声音转换成文字时，系统可以整理到什么程度。" />
      <div className="mode-list">
        <button className="mode-card mode-card--selected">
          <span className="mode-radio" aria-hidden="true"><span /></span>
          <span className="mode-copy">
            <strong>轻量改写</strong>
            <small>清理无语义口头词、重复和自我修正，保留数字、否定和语气。</small>
          </span>
          <span className="recommended-tag">默认</span>
        </button>
        <button className="mode-card">
          <span className="mode-radio" aria-hidden="true" />
          <span className="mode-copy">
            <strong>原声转写</strong>
            <small>只处理标点和连续重复，尽量保留说话时的词序与用词。</small>
          </span>
        </button>
      </div>
      <div className="guardrail-note">
        <ShieldCheck size={20} weight="duotone" />
        <div><strong>语义保护始终生效</strong><p>任何模式都不会补充没有说过的事实，也不会把“可能”改成确定表达。</p></div>
      </div>
    </section>
  );
}

function DictionaryPage({ showToast }) {
  const [words, setWords] = useState(["AutoGLM", "Typeless", "Superwhisper"]);
  const addWord = () => {
    if (words.includes("voice input")) {
      showToast("词条已存在");
      return;
    }
    setWords((current) => [...current, "voice input"]);
    showToast("已添加示例词条");
  };
  return (
    <section className="page-shell">
      <SectionHeader title="个人词典" description="让产品名、英文缩写和人名稳定输出成你期望的写法。" />
      <div className="toolbar-row">
        <span>{words.length} 个词条</span>
        <button className="primary-button primary-button--small" onClick={addWord}><Plus size={16} weight="bold" />添加词条</button>
      </div>
      <div className="dictionary-list">
        {words.map((word) => (
          <div className="dictionary-row" key={word}>
            <BookOpenText size={18} />
            <strong>{word}</strong>
            <span>保持原样</span>
            <button aria-label={`删除 ${word}`} onClick={() => setWords((current) => current.filter((item) => item !== word))}><Trash size={17} /></button>
          </div>
        ))}
      </div>
    </section>
  );
}

function SettingsPage({
  historyEnabled,
  setHistoryEnabled,
  asrModel,
  setAsrModel,
  rewriteModel,
  setRewriteModel,
  onSaveModels,
  shortcut,
  shortcutMode,
  onEditShortcut,
  onShortcutModeChange,
}) {
  return (
    <section className="page-shell">
      <SectionHeader title="设置" description="配置云端模型、录音快捷键与本地偏好。" />
      <div className="settings-section-heading">
        <div>
          <h2>模型配置</h2>
          <p>两个阶段独立选择，原声转写完成后才进入改写。</p>
        </div>
        <StatusPill icon={Cloud}>阿里云百炼 · 已连接</StatusPill>
      </div>
      <div className="model-pipeline" aria-label="语音输入模型链路">
        <article className="model-stage-card">
          <div className="model-stage-heading">
            <span className="stage-number">1</span>
            <div><h3>阶段 1 · ASR 模型</h3><p>音频 → 原声转写</p></div>
          </div>
          <label className="model-field">
            <span>模型</span>
            <select aria-label="ASR 模型" value={asrModel} onChange={(event) => setAsrModel(event.target.value)}>
              {asrModelOptions.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}
            </select>
          </label>
          <code>{asrModel}</code>
        </article>

        <div className="model-pipeline-arrow" aria-hidden="true"><ArrowRight size={18} weight="bold" /></div>

        <article className="model-stage-card">
          <div className="model-stage-heading">
            <span className="stage-number">2</span>
            <div><h3>阶段 2 · 改写模型</h3><p>原声转写 → 轻量改写</p></div>
          </div>
          <label className="model-field">
            <span>模型</span>
            <select aria-label="改写模型" value={rewriteModel} onChange={(event) => setRewriteModel(event.target.value)}>
              {rewriteModelOptions.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}
            </select>
          </label>
          <code>{rewriteModel}</code>
        </article>
      </div>
      <div className="model-save-row">
        <p>保存后，从下一次语音输入开始生效。</p>
        <button className="primary-button" onClick={onSaveModels}>保存模型配置</button>
      </div>

      <h2 className="settings-subheading">常规</h2>
      <div className="settings-group">
        <div className="setting-row">
          <div>
            <strong>录音快捷键</strong>
            <p>{shortcutMode === "hold" ? "按住开始，松开结束" : "按一次开始，再按一次结束"}</p>
          </div>
          <div className="shortcut-setting-control">
            <kbd>{shortcut}</kbd>
            <button className="secondary-button shortcut-edit-button" onClick={onEditShortcut}>更改快捷键</button>
          </div>
        </div>
        <div className="setting-row">
          <div><strong>触发方式</strong><p>决定快捷键如何开始和结束录音</p></div>
          <select
            className="setting-select"
            aria-label="触发方式"
            value={shortcutMode}
            onChange={(event) => onShortcutModeChange(event.target.value)}
          >
            <option value="hold">按住说话</option>
            <option value="toggle">按键切换</option>
          </select>
        </div>
        <div className="setting-row">
          <div><strong>完整本地历史</strong><p>默认关闭；最近一次结果只在内存中保留 5 分钟</p></div>
          <button
            className={`switch ${historyEnabled ? "switch--on" : ""}`}
            role="switch"
            aria-checked={historyEnabled}
            aria-label="完整本地历史"
            onClick={() => setHistoryEnabled((value) => !value)}
          ><span /></button>
        </div>
        <div className="setting-row setting-row--stack">
          <div><strong>云端处理</strong><p>音频用于语音识别，原声转写用于轻量改写。服务端不持久化正文，也不用于训练。</p></div>
          <StatusPill>处理完成即删除</StatusPill>
        </div>
      </div>
    </section>
  );
}

function HistoryPage({
  result,
  usingRaw,
  setUsingRaw,
  originalOpen,
  setOriginalOpen,
  copied,
  onCopy,
  onUndo,
  onRestoreDemo,
}) {
  if (!result) {
    return (
      <section className="page-shell empty-page">
        <div className="empty-icon"><ClockCounterClockwise size={28} weight="duotone" /></div>
        <h1>还没有最近输入</h1>
        <p>完成一次语音输入后，轻量改写和原声转写会出现在这里。</p>
        <button className="secondary-button" onClick={onRestoreDemo}><ArrowCounterClockwise size={17} />恢复演示内容</button>
      </section>
    );
  }

  return (
    <section className="history-page">
      <div className="history-heading-row">
        <div className="history-heading-copy">
          <SectionHeader title="最近一次输入" />
          <time dateTime={result.completedAt.toISOString()}>
            {new Intl.DateTimeFormat("zh-CN", { dateStyle: "medium", timeStyle: "short" }).format(result.completedAt)}
          </time>
        </div>
        <StatusPill icon={Cloud}>云端处理完成 · 内容未留存</StatusPill>
      </div>

      <article className={`result-card ${usingRaw ? "result-card--raw" : ""}`}>
        <div className="card-title-row">
          <div className="result-label">
            <span className="result-icon"><Sparkle size={17} weight="fill" /></span>
            <div><h2>{usingRaw ? "原声版本" : "轻量改写"}</h2><span>{usingRaw ? "已恢复原声转写" : "保留原意，清理口头表达"}</span></div>
          </div>
          <div className="card-actions">
            <button onClick={() => setUsingRaw((value) => !value)}>
              <ArrowCounterClockwise size={17} />
              {usingRaw ? "恢复改写" : "恢复原声"}
            </button>
            <button onClick={onCopy}>
              {copied ? <Check size={17} weight="bold" /> : <Copy size={17} />}
              {copied ? "已复制" : "复制"}
            </button>
          </div>
        </div>
        <p className="result-text">{usingRaw ? result.rawText : result.rewrittenText}</p>
        <div className="semantic-note">
          <ShieldCheck size={16} weight="fill" />
          {usingRaw ? "这是识别模型返回的原始文字版本。" : "数字、专有名词、否定关系和不确定语气保持不变。"}
        </div>
      </article>

      <div className={`original-card ${originalOpen ? "original-card--open" : ""}`}>
        <button
          className="original-trigger"
          aria-expanded={originalOpen}
          onClick={() => setOriginalOpen((value) => !value)}
        >
          <span className="original-title"><Waveform size={18} />原声转写</span>
          <span className="original-meta">已标出被清理的口头词 <CaretDown size={16} /></span>
        </button>
        <div className="original-content" aria-hidden={!originalOpen}>
          <p>{highlightedRawText(result)}</p>
          <div className="mark-legend"><span />浅黄色词语在轻量改写中被清理</div>
        </div>
      </div>

      <button className="danger-button" onClick={onUndo}><Trash size={17} />撤销本次输入</button>
    </section>
  );
}

function ConfirmDialog({ open, onClose, onConfirm }) {
  const cancelRef = useRef(null);
  useEffect(() => {
    if (open) cancelRef.current?.focus();
  }, [open]);

  if (!open) return null;
  return (
    <div className="dialog-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onClose()}>
      <div className="dialog" role="dialog" aria-modal="true" aria-labelledby="undo-title">
        <div className="dialog-icon"><Trash size={20} weight="duotone" /></div>
        <h2 id="undo-title">撤销本次输入？</h2>
        <p>最近一次结果会从当前窗口移除。原型不会修改系统里的真实文本。</p>
        <div className="dialog-actions">
          <button className="secondary-button" ref={cancelRef} onClick={onClose}>取消</button>
          <button className="destructive-button" onClick={onConfirm}>撤销输入</button>
        </div>
      </div>
    </div>
  );
}

function ShortcutDialog({ open, currentShortcut, onClose, onSave }) {
  const captureRef = useRef(null);
  const [capturedShortcut, setCapturedShortcut] = useState("");

  useEffect(() => {
    if (!open) {
      setCapturedShortcut("");
      return;
    }
    setCapturedShortcut("");
    window.requestAnimationFrame(() => captureRef.current?.focus());
  }, [open]);

  useEffect(() => {
    if (!open) return undefined;
    const captureShortcut = (event) => {
      event.preventDefault();
      event.stopPropagation();
      if (event.key === "Escape") {
        onClose();
        return;
      }
      const nextShortcut = normalizeShortcut(event);
      if (nextShortcut) setCapturedShortcut(nextShortcut);
    };
    window.addEventListener("keydown", captureShortcut, true);
    return () => window.removeEventListener("keydown", captureShortcut, true);
  }, [open, onClose]);

  if (!open) return null;
  return (
    <div className="dialog-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onClose()}>
      <div className="dialog shortcut-dialog" role="dialog" aria-modal="true" aria-labelledby="shortcut-title">
        <div className="dialog-icon shortcut-dialog-icon"><Keyboard size={20} weight="duotone" /></div>
        <h2 id="shortcut-title">设置录音快捷键</h2>
        <p>请按下包含字母、数字或功能键的组合。仅按修饰键不会保存，Esc 取消。</p>
        <button
          ref={captureRef}
          type="button"
          className={`shortcut-capture ${capturedShortcut ? "shortcut-capture--ready" : ""}`}
          aria-label="快捷键捕获区"
        >
          <small>{capturedShortcut ? "新的快捷键" : "当前快捷键"}</small>
          <strong>{capturedShortcut || currentShortcut}</strong>
          <span>{capturedShortcut ? "可以保存，也可以直接重新按键" : "请按下新的快捷键"}</span>
        </button>
        <p className="shortcut-example">例如 Control + Shift + Space</p>
        <div className="dialog-actions">
          <button className="secondary-button" onClick={onClose}>取消</button>
          <button className="primary-button" disabled={!capturedShortcut} onClick={() => onSave(capturedShortcut)}>保存快捷键</button>
        </div>
      </div>
    </div>
  );
}

function RecorderCapsule({ state, seconds, onPrimary, shortcut, shortcutMode }) {
  const holdMode = shortcutMode === "hold";
  const config = useMemo(() => ({
    idle: { icon: Microphone, title: "待命", hint: `${holdMode ? "按住" : "按"} ${shortcut} 开始说话`, action: "开始录音" },
    recording: { icon: Waveform, title: `正在听 · ${formatDuration(seconds)}`, hint: `${holdMode ? "松开" : "再按"} ${shortcut} 结束`, action: "结束录音" },
    recognizing: { icon: CloudArrowUp, title: "正在处理", hint: "正在整理输入内容", action: "正在处理" },
    success: { icon: CheckCircle, title: "已输入", hint: "内容已写入当前文本框", action: "再录一次" },
    cancelled: { icon: X, title: "已取消", hint: "没有写入内容", action: "重新录音" },
  })[state], [state, seconds, holdMode, shortcut]);
  const Icon = config.icon;
  const processing = state === "recognizing";
  const footerAction = state === "idle" ? "开始" : state === "success" ? "再录一次" : state === "cancelled" ? "重新录音" : "处理中";
  const footerStatus = state === "idle" ? "随时可以开始" : state === "success" ? "已写入" : state === "cancelled" ? "未写入" : "请稍候";

  return (
    <div className={`recorder recorder--${state}`}>
      <button className="recorder-surface" onClick={onPrimary} disabled={processing} aria-label={config.action}>
        <span className="recorder-main">
          {state === "recording" ? (
            <span className="recording-waveform" aria-hidden="true">
              <img src="/assets/recording-waveform.png" alt="" />
            </span>
          ) : (
            <span className="recorder-status">
              <span className="recorder-status-icon">
                {processing ? <SpinnerGap size={18} weight="bold" /> : <Icon size={18} weight={state === "idle" ? "fill" : "bold"} />}
              </span>
              <span className="recorder-status-copy"><strong>{config.title}</strong><small>{config.hint}</small></span>
            </span>
          )}
        </span>
        <span className="recorder-footer">
          {state === "recording" ? (
            <>
              <span className="recording-time"><Waveform size={12} weight="bold" />{formatDuration(seconds)}</span>
              <span className="recording-shortcuts">{shortcutMode === "hold" ? "松开" : "再按"} <kbd>{shortcut}</kbd> 结束 <span aria-hidden="true">·</span> <kbd>Esc</kbd> 取消</span>
            </>
          ) : (
            <>
              <span className="recorder-footer-status">{footerStatus}</span>
              <span className="recorder-footer-action">{state !== "recognizing" && <kbd>{shortcut}</kbd>}{footerAction}</span>
            </>
          )}
        </span>
      </button>
    </div>
  );
}

export function App() {
  const [page, setPage] = useState("history");
  const [usingRaw, setUsingRaw] = useState(false);
  const [originalOpen, setOriginalOpen] = useState(true);
  const [historyResult, setHistoryResult] = useState(null);
  const [copied, setCopied] = useState(false);
  const [toast, setToast] = useState("");
  const [dialogOpen, setDialogOpen] = useState(false);
  const [recorderState, setRecorderState] = useState("idle");
  const [seconds, setSeconds] = useState(0);
  const [historyEnabled, setHistoryEnabled] = useState(false);
  const [asrModel, setAsrModel] = useState("qwen3-asr-flash-realtime");
  const [rewriteModel, setRewriteModel] = useState("qwen-plus");
  const [shortcut, setShortcut] = useState("Fn");
  const [shortcutMode, setShortcutMode] = useState("hold");
  const [shortcutDialogOpen, setShortcutDialogOpen] = useState(false);
  const timers = useRef([]);
  const shortcutPressedCode = useRef("");

  const clearTimers = () => {
    timers.current.forEach((timer) => window.clearTimeout(timer));
    timers.current = [];
  };

  useEffect(() => () => clearTimers(), []);

  useEffect(() => {
    if (recorderState !== "recording") return undefined;
    const interval = window.setInterval(() => setSeconds((value) => value + 1), 1000);
    return () => window.clearInterval(interval);
  }, [recorderState]);

  useEffect(() => {
    const onKeyDown = (event) => {
      if (event.key !== "Escape") return;
      if (dialogOpen) setDialogOpen(false);
      else if (recorderState === "recording") cancelRecording();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  });

  useEffect(() => {
    if (!toast) return undefined;
    const timer = window.setTimeout(() => setToast(""), 2200);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const showToast = (message) => setToast(message);

  const startRecording = () => {
    clearTimers();
    setSeconds(0);
    setRecorderState("recording");
  };

  const finishRecording = () => {
    clearTimers();
    setRecorderState("recognizing");
    timers.current = [
      window.setTimeout(() => {
        setHistoryResult(createCompletedHistoryResult());
        setUsingRaw(false);
        setOriginalOpen(true);
        setPage("history");
        setRecorderState("success");
        showToast("轻量改写已完成，内容未留存");
      }, 1900),
      window.setTimeout(() => setRecorderState("idle"), 3900),
    ];
  };

  const cancelRecording = () => {
    clearTimers();
    setRecorderState("cancelled");
    timers.current = [window.setTimeout(() => setRecorderState("idle"), 1500)];
  };

  const handleRecorder = () => {
    if (recorderState === "recording") finishRecording();
    else if (recorderState !== "recognizing") startRecording();
  };

  useEffect(() => {
    const onShortcutKeyDown = (event) => {
      if (shortcutDialogOpen || event.repeat || !matchesShortcut(event, shortcut)) return;
      event.preventDefault();

      if (shortcutMode === "toggle") {
        if (recorderState === "recording") finishRecording();
        else if (recorderState !== "recognizing") startRecording();
        return;
      }

      if (shortcutMode === "hold" && recorderState !== "recording" && recorderState !== "recognizing") {
        shortcutPressedCode.current = event.code || event.key;
        startRecording();
      }
    };

    const onShortcutKeyUp = (event) => {
      if (shortcutDialogOpen || shortcutMode !== "hold" || !shortcutPressedCode.current) return;
      if ((event.code || event.key) !== shortcutPressedCode.current) return;
      event.preventDefault();
      shortcutPressedCode.current = "";
      if (recorderState === "recording") finishRecording();
    };

    window.addEventListener("keydown", onShortcutKeyDown);
    window.addEventListener("keyup", onShortcutKeyUp);
    return () => {
      window.removeEventListener("keydown", onShortcutKeyDown);
      window.removeEventListener("keyup", onShortcutKeyUp);
    };
  }, [shortcut, shortcutMode, shortcutDialogOpen, recorderState]);

  const copyResult = async () => {
    if (!historyResult) return;
    const value = usingRaw ? historyResult.rawText : historyResult.rewrittenText;
    try {
      await navigator.clipboard.writeText(value);
    } catch {
      const textarea = document.createElement("textarea");
      textarea.value = value;
      textarea.style.position = "fixed";
      textarea.style.opacity = "0";
      document.body.appendChild(textarea);
      textarea.select();
      document.execCommand("copy");
      textarea.remove();
    }
    setCopied(true);
    showToast("已复制当前版本");
    window.setTimeout(() => setCopied(false), 1500);
  };

  const undoResult = () => {
    setHistoryResult(null);
    setDialogOpen(false);
    showToast("本次输入已撤销");
  };

  const renderPage = () => {
    if (page === "home") return <HomePage onStart={startRecording} shortcut={shortcut} shortcutMode={shortcutMode} />;
    if (page === "modes") return <ModesPage />;
    if (page === "dictionary") return <DictionaryPage showToast={showToast} />;
    if (page === "settings") return (
      <SettingsPage
        historyEnabled={historyEnabled}
        setHistoryEnabled={setHistoryEnabled}
        asrModel={asrModel}
        setAsrModel={setAsrModel}
        rewriteModel={rewriteModel}
        setRewriteModel={setRewriteModel}
        onSaveModels={() => showToast("模型配置已保存，下次输入生效")}
        shortcut={shortcut}
        shortcutMode={shortcutMode}
        onEditShortcut={() => setShortcutDialogOpen(true)}
        onShortcutModeChange={(nextMode) => {
          setShortcutMode(nextMode);
          showToast("触发方式已更新");
        }}
      />
    );
    return (
      <HistoryPage
        result={historyResult}
        usingRaw={usingRaw}
        setUsingRaw={setUsingRaw}
        originalOpen={originalOpen}
        setOriginalOpen={setOriginalOpen}
        copied={copied}
        onCopy={copyResult}
        onUndo={() => setDialogOpen(true)}
        onRestoreDemo={() => setHistoryResult(createDemoHistoryResult())}
      />
    );
  };

  return (
    <main className="desktop-stage">
      <div className="app-window">
        <header className="titlebar">
          <div className="traffic-lights" aria-label="窗口控制">
            <span className="traffic-light traffic-light--red" />
            <span className="traffic-light traffic-light--yellow" />
            <span className="traffic-light traffic-light--green" />
          </div>
          <div className="app-title">声流</div>
          <div className="titlebar-spacer" />
        </header>
        <div className="app-body">
          <aside className="sidebar" aria-label="主导航">
            <nav>
              {navItems.map(({ id, label, icon: Icon }) => (
                <button key={id} className={page === id ? "is-active" : ""} onClick={() => setPage(id)} aria-current={page === id ? "page" : undefined}>
                  <Icon size={21} weight={page === id ? "fill" : "regular"} />
                  <span>{label}</span>
                </button>
              ))}
            </nav>
            <div className="sidebar-footer">
              <span className="cloud-dot" />
              <span><strong>云端模型</strong><small>在线 · 不留存</small></span>
            </div>
          </aside>
          <div className="content-area">{renderPage()}</div>
        </div>
      </div>

      <RecorderCapsule
        state={recorderState}
        seconds={seconds}
        onPrimary={handleRecorder}
        shortcut={shortcut}
        shortcutMode={shortcutMode}
      />
      <ConfirmDialog open={dialogOpen} onClose={() => setDialogOpen(false)} onConfirm={undoResult} />
      <ShortcutDialog
        open={shortcutDialogOpen}
        currentShortcut={shortcut}
        onClose={() => setShortcutDialogOpen(false)}
        onSave={(nextShortcut) => {
          setShortcut(nextShortcut);
          setShortcutDialogOpen(false);
          showToast("快捷键已保存，下次输入生效");
        }}
      />
      <div className={`toast ${toast ? "toast--visible" : ""}`} role="status" aria-live="polite">
        <CheckCircle size={17} weight="fill" />{toast}
      </div>
    </main>
  );
}

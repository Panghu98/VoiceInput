import React, {useEffect, useRef, useState} from 'react';
import {Eye, EyeSlash, CheckCircle, WarningCircle, ArrowCounterClockwise, SpinnerGap} from '@phosphor-icons/react';

// Preview default derived from SpeechPipeline.swift's rewrite rules. Dynamic
// transcript, dictionary, grammar mode and response schema remain app-managed.
export const DEFAULT_REWRITE_PROMPT = `你是中文语音输入整理器。请只处理这一次转写，严格保留原意；保留数字、否定、时间、专有名词和不确定语气，不补充事实。

清理无语义口头词、连续重复和自我修正。

内容排版：只在原声关系明确时选择最小必要结构。
- 有先后关系、步骤、排名或明确编号时，保持原始顺序，使用连续的纯文本编号，每行以“1. ”、“2. ”、“3. ”开头。
- 多个无先后关系的并列事项时，保持原始顺序，使用纯文本项目列表，每行以“- ”开头，不得虚构先后关系。
- 多个完整主题不适合列举时，用空行分段。
- 单一短句或结构不明确时保持单段，不要强制列表化。
- 原文已有的总领句必须保留在列表之前，允许仅把句末标点改为冒号；尤其不得删除其中的目的、动作、范围、对象、数量和条件。
- 不要添加原文没有的标题、总结、表格、引言或结尾；原文已有的总领句不是可删除的标题或引言。
- 不得新增、合并、删除、重排任何事项，也不得删除列表项之外的有效信息。`;

export default function ModelStage({id, draft, saved, catalog, scenario, onChange, onSave, onNotice}) {
  const rewrite = id === 'rewrite';
  const name = rewrite ? '轻量改写' : '语音识别';
  const dirty = JSON.stringify(draft) !== JSON.stringify(saved);
  const [visible, setVisible] = useState(false);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const [undoPrompt, setUndoPrompt] = useState(null);
  const request = useRef(0), timer = useRef(null), editor = useRef(null);
  useEffect(() => () => {request.current++; clearTimeout(timer.current)}, []);
  function change(patch) {
    request.current++;
    clearTimeout(timer.current);
    setStatus(''); setError('');
    onChange(patch);
  }
  const validURL = /^(https|wss):\/\/\S+$/.test(draft.url);
  function validate() {
    if (!draft.key.trim()) {setError('请填写演示密钥。'); return}
    if (!validURL) {setError('请输入有效的 https:// 或 wss:// 服务地址。'); return}
    setError(''); setStatus('busy');
    const current = ++request.current;
    timer.current = setTimeout(() => {
      if (current !== request.current) return;
      setStatus(scenario === 'failure' ? 'bad' : scenario === 'network' ? 'offline' : 'ok');
    }, 800);
  }
  function save() {
    if (rewrite && !draft.prompt.trim()) {setError('系统提示词不能为空。可以重置为默认。'); editor.current?.focus(); return}
    if (!validURL) {setError('请输入有效的 https:// 或 wss:// 服务地址。'); return}
    setError(''); setUndoPrompt(null); onSave(); onNotice(`${name}已保存到本次预览`);
  }
  function resetPrompt() {
    setUndoPrompt(draft.prompt);
    change({prompt: DEFAULT_REWRITE_PROMPT});
    onNotice(JSON.stringify({...draft,prompt:DEFAULT_REWRITE_PROMPT}) === JSON.stringify(saved) ? '已恢复默认，与已保存内容一致' : '提示词已恢复默认，保存后生效');
  }
  return <section className="ap-stage" aria-labelledby={`${id}-title`}>
    <header className="ap-stage-heading"><h2 id={`${id}-title`}>{name}</h2><span>{rewrite ? '原声转写 → 轻量改写' : '音频 → 原声转写'}</span></header>
    <div className="ap-stage-row"><label htmlFor={`${id}-model`}>模型</label><select id={`${id}-model`} aria-label={`${name}模型`} value={draft.id} onChange={e => {
      const model = catalog.find(item => item.id === e.target.value);
      change({...model, key: model.provider === draft.provider ? draft.key : ''});
    }}>{catalog.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}</select></div>
    <div className="ap-stage-row"><label htmlFor={`${id}-key`}>API Key</label><div className="ap-secret"><input id={`${id}-key`} aria-label={`${name} API Key`} type={visible ? 'text' : 'password'} value={draft.key} autoComplete="off" spellCheck={false} placeholder="仅填写演示密钥" onChange={e => change({key: e.target.value})}/><button className="ap-icon-button" aria-label={`${visible ? '隐藏' : '显示'}${name}密钥`} onClick={() => setVisible(!visible)}>{visible ? <EyeSlash size={18}/> : <Eye size={18}/>}</button></div></div>
    {rewrite && <>
      <div className="ap-stage-row"><span>语法校验</span><button className={`ap-switch ${draft.grammar ? 'on' : ''}`} role="switch" aria-label="语法校验" aria-checked={draft.grammar} onClick={() => change({grammar: !draft.grammar})}><span/></button></div>
      <div className="ap-prompt-field">
        <div className="ap-prompt-heading"><label htmlFor="rewrite-prompt">系统提示词</label><button disabled={draft.prompt === DEFAULT_REWRITE_PROMPT} onClick={resetPrompt}><ArrowCounterClockwise size={15}/>重置为默认</button></div>
        <textarea id="rewrite-prompt" ref={editor} aria-describedby="prompt-help" aria-invalid={!!error && !draft.prompt.trim()} rows={4} spellCheck={false} value={draft.prompt} onChange={e => {setUndoPrompt(null); change({prompt: e.target.value})}}/>
        <div className="ap-prompt-help" id="prompt-help"><span>{undoPrompt !== null ? (dirty ? '已恢复默认，保存后生效。' : '已恢复默认，与已保存内容一致。') : '只影响轻量改写，修改后需保存。'}</span>{undoPrompt !== null && <button className="ap-text" onClick={() => {change({prompt: undoPrompt}); setUndoPrompt(null); onNotice('已撤销提示词重置')}}>撤销重置</button>}</div>
      </div>
    </>}
    <details className="ap-advanced"><summary>高级连接</summary><div className="ap-field"><label htmlFor={`${id}-url`}>服务地址</label><input id={`${id}-url`} value={draft.url} onChange={e => change({url: e.target.value})}/><span className="ap-muted">模型标识：{draft.id}</span></div></details>
    {(error || status) && <div className={`ap-stage-feedback ${error || status === 'bad' || status === 'offline' ? 'error' : ''}`} role="status">{error ? <><WarningCircle size={16}/>{error}</> : status === 'busy' ? <><SpinnerGap className="ap-spin" size={16}/>正在验证连接…</> : status === 'bad' ? '密钥无效，请检查后重试。草稿已保留。' : status === 'offline' ? '暂时无法连接，请稍后重试。草稿已保留。' : <><CheckCircle size={16}/>连接正常 · 演示结果，未自动保存</>}</div>}
    <footer className="ap-stage-actions"><span className={`ap-stage-state ${dirty ? 'dirty' : ''}`}>{!dirty && <CheckCircle size={16}/>} {dirty ? '未保存' : '已保存'}</span><div>{dirty && <button onClick={() => {change({...saved}); setUndoPrompt(null)}}>还原更改</button>}<button disabled={status === 'busy'} onClick={validate}>验证连接</button><button className="ap-primary" aria-label={`保存${name}`} disabled={!dirty || status === 'busy'} onClick={save}>保存</button></div></footer>
  </section>;
}

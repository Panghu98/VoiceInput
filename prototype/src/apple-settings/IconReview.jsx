import React, {useEffect, useRef, useState} from 'react';
import {Check, Microphone, SpinnerGap, ArrowClockwise} from '@phosphor-icons/react';

const example = '明天下午三点开会，记得带上项目方案。';
const states = {
  success: {title:'输入完成', detail:'文字已写入当前文本框', icon:Check, action:'再录一次'},
  recording: {title:'正在聆听', detail:'说完后，点击结束录音', icon:Microphone, action:'结束录音'},
  processing: {title:'正在处理', detail:'正在整理输入内容', icon:SpinnerGap, action:'请稍候'},
};

export default function IconReview() {
  const [state, setState] = useState('success');
  const [text, setText] = useState(example);
  const [iteration, setIteration] = useState(0);
  const timer = useRef(null);
  useEffect(() => () => clearTimeout(timer.current), []);
  const complete = () => {
    clearTimeout(timer.current);
    setText('');
    setState('processing');
    timer.current = setTimeout(() => {setText(example);setIteration(value => value + 1);setState('success')}, 1400);
  };
  const showComplete = () => {
    clearTimeout(timer.current);setText(example);setIteration(value => value + 1);setState('success');
  };
  const next = () => {
    if (state === 'success') {clearTimeout(timer.current);setText('');setState('recording')}
    else if (state === 'recording') complete();
  };
  const current = states[state];
  const Icon = current.icon;
  return <div className="ap-icon-review ap-completion-review">
    <p className="ap-review-context">输入完成时，给出一个轻巧、明确的确认。</p>
    <div className="ap-completion-stage">
      <div className="ap-completion-document">
        <span className="ap-completion-document-label">当前文本框 · 演示</span>
        <div className="ap-completion-text" role="textbox" aria-label="演示文本框" aria-readonly="true" tabIndex={0}>{text || <span className="ap-completion-placeholder">等待语音输入…</span>}</div>
      </div>
      <section className={`ap-completion-window is-${state}`} aria-label="输入反馈浮窗">
        <div className="ap-completion-main" role="status" aria-live="polite" aria-atomic="true">
          <span key={`${state}-${iteration}`} className="ap-completion-mark"><Icon size={16} weight="bold" aria-hidden="true"/></span>
          <div className="ap-completion-copy"><strong>{current.title}</strong><span>{current.detail}</span></div>
        </div>
        <div className="ap-completion-footer"><span>{state === 'success' ? '可以继续输入' : state === 'recording' ? '正在录音' : '请稍候'}</span><button disabled={state === 'processing'} onClick={next} aria-label={current.action}>{state !== 'processing' && <kbd>Fn</kbd>}{current.action}</button></div>
      </section>
    </div>
    <div className="ap-completion-review-actions"><span>实际大小 · 完整交互预览</span><div><button onClick={complete}><ArrowClockwise size={14} aria-hidden="true"/>重播完成过程</button><button onClick={showComplete}>查看完成态</button></div></div>
    <p className="ap-completion-note">点击浮窗里的“再录一次”可体验下一次输入。此处仅演示，不使用麦克风。</p>
  </div>;
}

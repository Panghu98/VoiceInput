import Foundation

var failed = 0
var passed = 0
func check(_ condition: Bool, _ name: String) {
    if condition { passed += 1; print("通过 \(name)") }
    else { failed += 1; print("失败 \(name)") }
}
func matches(_ actual: ShortcutEvent?, _ expected: ShortcutEvent?) -> Bool {
    switch (actual, expected) {
    case (.pressed?, .pressed?), (.released?, .released?), (nil, nil): return true
    default: return false
    }
}

var state = FunctionKeyEdgeState()
check(matches(state.handle(keyCode: 63, functionDown: true), .pressed), "UT-FN-01 首次按下")
check(matches(state.handle(keyCode: 63, functionDown: true), nil), "UT-FN-02 重复按下不双触发")
check(matches(state.handle(keyCode: 63, functionDown: false), .released), "UT-FN-03 松开")
check(matches(state.handle(keyCode: 63, functionDown: false), nil), "UT-FN-04 重复松开无动作")
check(matches(state.handle(keyCode: 123, functionDown: true), nil), "UT-FN-05 方向键携带 Fn 标志不启动")
check(matches(state.reconcile(functionDown: true), nil), "UT-FN-06 轮询不能合成按下")
_ = state.handle(keyCode: 63, functionDown: true)
check(matches(state.reconcile(functionDown: false), .released), "UT-FN-07 物理松开修复漏收释放")
check(matches(state.handle(keyCode: 63, functionDown: true), .pressed), "UT-FN-08 修复后下一次按下有效")
check(matches(state.reset(functionDown: true), .released), "UT-FN-09 重建清理旧按下")
check(matches(state.handle(keyCode: 63, functionDown: true), nil), "UT-FN-10 重建时仍按住不再次启动")
check(matches(state.handle(keyCode: 63, functionDown: false), nil), "UT-FN-11 重建后先松开不产生多余动作")
check(matches(state.handle(keyCode: 63, functionDown: true), .pressed), "UT-FN-12 下一次真实按下恢复")
check(matches(state.handle(keyCode: 56, functionDown: false), .released), "UT-FN-13 其他修饰键确认 Fn 已松开时恢复")
_ = state.reset(functionDown: true)
_ = state.reconcile(functionDown: false)
check(matches(state.handle(keyCode: 63, functionDown: true), .pressed), "UT-FN-14 轮询松开解除恢复抑制")
print("结果：\(passed) 通过，\(failed) 失败")
if failed > 0 { exit(1) }

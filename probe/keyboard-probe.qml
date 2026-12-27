import QtQuick 2.12

// 输入框桥接探针（2026-12-27 上游共享 inputPage API 接入）
//
// 钉住 4 件事：
//   ① 没有宿主 inputPage 时（qmlscene / 老宿主）hostInputPage 探测为 null，不报错
//   ② 有 inputPage 时 open(prefill) 走新 API：传入 text / allowEmpty=true /
//      onAccepted / onDismissed 回调；回调触发对应的 accepted / dismissed 信号
//   ③ 连续 open：空串、undefined（沿用上次预填）、重新打开都正确传 text
//   ④ 没有 inputPage 时回退 legacy 路径：qmlCreateComponent 不存在只告警不抛错，
//      不误发 accepted/dismissed
Item {
    id: root
    width: 320
    height: 100

    property int bad: 0
    property int pass: 0
    property int gotAccepted: 0
    property string acceptedText: ""
    property int gotDismissed: 0
    property var kb: null

    function ok(cond, label) {
        if (cond) { pass++; console.log("  OK   " + label) }
        else      { bad++; console.log("  BAD  " + label) }
    }

    // 模拟宿主 inputPage：记录 open 选项，供测试手工触发回调
    property var mock: ({
        calls: 0,
        last: null,
        open: function(opts) {
            this.calls++
            this.last = opts
            return true
        }
    })

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/components/VirtualKeyboardInput.qml"
        onStatusChanged: {
            if (status === Loader.Error) { console.log("KBD LOAD-ERROR"); Qt.quit(); return }
            if (status !== Loader.Ready) return
            root.kb = ld.item
            tm.start()
        }
    }

    Timer {
        id: tm
        interval: 80
        repeat: false
        running: false
        onTriggered: root.run()
    }

    function run() {
        var kb = root.kb
        kb.accepted.connect(function(c) { root.gotAccepted++; root.acceptedText = c })
        kb.dismissed.connect(function() { root.gotDismissed++ })

        console.log("--- ① 无宿主 inputPage 时安全降级 ---")
        ok(kb.hostInputPage === null,
           "qmlscene 下探测 hostInputPage=null（实际 " + kb.hostInputPage + "）")

        console.log("--- ② 新宿主 inputPage 路径 ---")
        kb.hostInputPage = root.mock
        kb.open("夜曲")
        var m = root.mock
        ok(m.calls === 1, "inputPage.open 被调用 1 次（实际 " + m.calls + "）")
        ok(!!m.last && m.last.text === "夜曲", "预填文本传给 text（实际「"
           + (m.last ? m.last.text : "无") + "」）")
        ok(!!m.last && m.last.allowEmpty === true, "allowEmpty=true（保留确认空文本能力）")
        ok(!!m.last && typeof m.last.onAccepted === "function", "传了 onAccepted 回调")
        ok(!!m.last && typeof m.last.onDismissed === "function", "传了 onDismissed 回调")
        // 模拟宿主确认/取消
        if (m.last && typeof m.last.onAccepted === "function") m.last.onAccepted("夜曲 (Live)")
        ok(root.gotAccepted === 1 && root.acceptedText === "夜曲 (Live)",
           "onAccepted → accepted 信号透传文本（" + root.acceptedText + "）")
        if (m.last && typeof m.last.onDismissed === "function") m.last.onDismissed()
        ok(root.gotDismissed === 1, "onDismissed → dismissed 信号（" + root.gotDismissed + "）")

        console.log("--- ③ 连续 open：空串 / 不带参沿用上次文本 ---")
        kb.open("")
        ok(m.calls === 2 && m.last.text === "", "open('') 传空串 text（实际「"
           + (m.last ? m.last.text : "无") + "」）")
        kb.open()
        ok(m.calls === 3 && m.last.text === "", "open() 不带参沿用上次文本（空串）")
        kb.open("新关键词")
        kb.open()
        ok(m.calls === 5 && m.last.text === "新关键词", "open() 不带参沿用上次文本（新关键词）")

        console.log("--- ④ 无 inputPage 时回退 legacy 分支 ---")
        kb.hostInputPage = null
        var threw = false
        try { kb.open("legacy") } catch (e) { threw = true; console.log("     抛错: " + e) }
        ok(!threw, "qmlCreateComponent 缺失时只告警不抛错")
        ok(m.calls === 5, "未误走新 API（mock 调用数仍为 5）")
        ok(root.gotAccepted === 1 && root.gotDismissed === 1, "未误发 accepted/dismissed")

        console.log("KBD DONE pass=" + pass + " bad=" + bad)
        Qt.quit()
    }
}

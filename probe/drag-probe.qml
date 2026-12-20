import QtQuick 2.12

// 进度条拖动探针（2026-12-20）：验证「能拖动 + 拖动时旁边歌词跟着变 + 松手才提交」。
//
// 为什么不能只测 main.qml 的 previewSeek/commitSeek 函数：
//   真正的交互在 PlayerPage.qml 的手势函数 progPress/progMove/progRelease/progCancel
//   （MouseArea 的 onPressed 等只做转发；其 pressed 信号与只读属性同名，
//   QML 侧发不出来 ⇒ 逻辑改为具名函数，探针直接走状态机）。
//   同时断言 MouseArea 存在、铺满进度条、preventStealing 已开。
//
// 断言点：
//   ① 按下即预览：进度、时间文字、歌词行同步到手指位置
//   ② 拖动中 now.json 的旧 pos 不把歌词拽回去
//   ③ 手柄随拖动位置走（视觉反馈）
//   ④ 松手提交：位置落到手指处，旧 pos 回来也不回弹
//   ⑤ 事件被取消：回到真实播放位置对应歌词
//   ⑥ 点按（按下即在同一处松手）仍有旧行为：跳到该位置
Item {
    width: 320
    height: 170

    property int bad: 0
    property int pass: 0
    property int step: 0
    property var ma: null
    property var pp: null
    property real maW: 1

    function ok(cond, label) {
        if (cond) { pass++; console.log("  OK   " + label) }
        else      { bad++; console.log("  BAD  " + label) }
    }

    function findByName(obj, name) {
        if (!obj) return null
        for (var i = 0; i < obj.children.length; i++) {
            var c = obj.children[i]
            if (c.objectName === name) return c
            var r = findByName(c, name)
            if (r) return r
        }
        return null
    }

    function run(it) {
        if (step === 0) {
            console.log("=== 进度条拖动（PlayerPage MouseArea 接线）===")
            it.page = "player"
            it.queue = [{ id: "s1", name: "甲", artist: "A", source: "netease" },
                        { id: "s2", name: "乙", artist: "B", source: "netease" }]
            it.queueIndex = 1
            it.currentSong = it.queue[1]
            it.lyricLines = [{ time: 0,  text: "零",   trans: "" },
                             { time: 10, text: "十",   trans: "" },
                             { time: 20, text: "二十", trans: "" },
                             { time: 30, text: "三十", trans: "" }]
            it.applyNow({ status: "playing", index: 2, pos: 2, dur: 100 })
            step = 1; Qt.callLater(function(){ tick() }); return
        }
        if (step === 1) {
            pp = findByName(ld.item, "gdPlayerPage")
            ma = findByName(ld.item, "gdPlayerProgTouch")
            ok(!!pp, "找到 PlayerPage（gdPlayerPage）")
            ok(!!ma, "找到进度条 MouseArea（gdPlayerProgTouch）")
            if (!ma) { finish(); return }
            maW = ma.width
            ok(maW > 50, "进度条可划区域够宽（" + Math.round(maW) + "px）")
            ok(ma.preventStealing === true, "preventStealing 已开（拖动不被外层抢事件）")
            ok(ld.item.lyricIndex === 0, "初始歌词行=0（pos=2）")
            // ① 按下在 25% 处
            pp.progPress(maW * 0.25)
            var cur = findByName(ld.item, "gdLyricCurOrig")
            ok(ld.item.seekPreview === true, "按下后进入预览态")
            ok(Math.abs(ld.item.displayTimePos - 25) < 0.01,
               "按下 25% → 显示位置=" + ld.item.displayTimePos + "（期望 25）")
            ok(ld.item.lyricIndex === 2, "按下 25% → 歌词行=" + ld.item.lyricIndex + "（期望 2）")
            ok(!!cur && cur.text === "二十", "歌词文字已跟到「二十」（实际「"
               + (cur ? cur.text : "?") + "」）")
            step = 2; Qt.callLater(function(){ tick() }); return
        }
        if (step === 2) {
            // ② 拖到 60%
            pp.progMove(maW * 0.6)
            var cur = findByName(ld.item, "gdLyricCurOrig")
            ok(Math.abs(ld.item.displayTimePos - 60) < 0.01,
               "拖到 60% → 显示位置=" + ld.item.displayTimePos + "（期望 60）")
            ok(ld.item.lyricIndex === 3, "拖到 60% → 歌词行=" + ld.item.lyricIndex + "（期望 3）")
            ok(!!cur && cur.text === "三十", "歌词文字已跟到「三十」（实际「"
               + (cur ? cur.text : "?") + "」）")
            // ③ 拖动中轮询回来的旧 pos 不许把预览拽回
            ld.item.applyNow({ status: "playing", index: 2, pos: 5, dur: 100 })
            ok(Math.abs(ld.item.displayTimePos - 60) < 0.01,
               "拖动中 now.json 旧 pos 不影响预览（仍 " + ld.item.displayTimePos + "）")
            ok(ld.item.lyricIndex === 3, "拖动中歌词行不被旧 pos 拽回（仍 " + ld.item.lyricIndex + "）")
            // 手柄位置：应与进度条 60% 对齐（手柄默认 10 宽，拖动时 14 宽）
            var thumb = findByName(ld.item, "gdPlayerProgThumb")
            var bar = findByName(ld.item, "gdPlayerProgBar")
            ok(!!thumb && !!bar, "找到手柄与进度条")
            if (thumb && bar) {
                var tx = thumb.mapToItem(bar, thumb.width / 2, 0).x
                console.log("     手柄中心 x=" + tx.toFixed(1) + "  条宽=" + bar.width
                            + "  60%=" + (bar.width * 0.6).toFixed(1))
                ok(Math.abs(tx - bar.width * 0.6) <= 1.5,
                   "手柄中心在 60% 处（偏差 " + Math.abs(tx - bar.width * 0.6).toFixed(1) + "px）")
            }
            step = 3; Qt.callLater(function(){ tick() }); return
        }
        if (step === 3) {
            // ④ 松手提交
            pp.progRelease(maW * 0.6)
            ok(ld.item.seekPreview === false, "松手后退出预览态")
            ok(Math.abs(ld.item.timePos - 60) < 0.01,
               "松手 → timePos=" + ld.item.timePos + "（期望 60）")
            ok(ld.item.lyricIndex === 3, "松手后歌词行=" + ld.item.lyricIndex + "（期望 3）")
            // 松手后旧 now.json pos 回来，不应回弹
            ld.item.applyNow({ status: "playing", index: 2, pos: 6, dur: 100 })
            ok(Math.abs(ld.item.displayTimePos - 60) < 0.01,
               "松手后旧 pos 不回弹（仍 " + ld.item.displayTimePos + "）")
            // 新 pos 靠近目标 → 恢复跟随
            ld.item.applyNow({ status: "playing", index: 2, pos: 60.4, dur: 100 })
            ok(Math.abs(ld.item.displayTimePos - 60.4) < 0.01,
               "新鲜 pos 到达后恢复跟随（" + ld.item.displayTimePos + "）")
            // ⑤ 事件被取消 → 回到真实位置对应歌词
            pp.progPress(maW * 0.1)
            ok(ld.item.seekPreview === true && ld.item.lyricIndex === 1,
               "再次按下 10% → 预览行=1（实际 " + ld.item.lyricIndex + "）")
            pp.progCancel()
            ok(ld.item.seekPreview === false, "canceled 后退出预览态")
            ok(Math.abs(ld.item.displayTimePos - 60.4) < 0.01,
               "canceled 后显示回到真实位置（" + ld.item.displayTimePos + "）")
            step = 4; Qt.callLater(function(){ tick() }); return
        }
        if (step === 4) {
            // ⑥ 点按（按下后在同一处松手）仍有旧「点哪跳哪」行为
            pp.progPress(maW * 0.8)
            pp.progRelease(maW * 0.8)
            ok(Math.abs(ld.item.timePos - 80) < 0.01,
               "点按 80% → timePos=" + ld.item.timePos + "（期望 80）")
            ok(ld.item.seekPreview === false, "点按后不在预览态")
            finish()
        }
    }

    function finish() {
        console.log("DRAG DONE pass=" + pass + " bad=" + bad)
        Qt.quit()
    }

    function tick() { run(ld.item) }

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/main.qml"

        onLoaded: {
            if (!ld.item) { console.log("DRAG FAIL 空对象"); Qt.quit(1); return }
            Qt.callLater(function(){ tick() })
        }
    }
}

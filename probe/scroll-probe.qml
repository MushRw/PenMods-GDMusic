import QtQuick 2.12

// 播放页歌词「手动翻动」探针（2026-12-27）
//
// 钉住 4 件事：
//   ① 歌词 ListView 开了手势滚动（interactive / 竖向 flick / 边界不回弹）
//   ② 手动滚动后为 manualScroll，期间切句不会把当前句强行拉回中间
//   ③ 停手 3.5s 后自动恢复跟随：manualScroll 复位、当前句回到歌词框中间
//   ④ 手动翻动期间当前句高亮仍跟随 lyricIndex（只是不自动滚动）
Item {
    id: root
    width: 320
    height: 170

    property int bad: 0
    property int pass: 0
    property int phase: 0
    property real yBefore: 0
    property real yAfterFlick: 0
    property int tickCount: 0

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

    function curOrig(it) { return findByName(it, "gdLyricCurOrig") }

    function centerDelta(cur, list) {
        if (!cur || !list) return 9999
        var col = cur.parent
        var dlg = (col && col.parent) ? col.parent : cur
        var y = list.mapFromItem(dlg, 0, dlg.height / 2).y
        return Math.abs(y - list.height / 2)
    }

    function line(t, text, trans) {
        return { time: t, text: text, trans: trans }
    }

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/main.qml"
        onStatusChanged: {
            if (status === Loader.Error) { console.log("SCROLL LOAD-ERROR"); Qt.quit(); return }
            if (status !== Loader.Ready) return
            var it = ld.item
            it.coverCollapsed = false
            it.page = "player"
            it.queue = [{ id: "1", source: "netease", name: "夜曲", artist: "周杰伦" }]
            it.queueIndex = 0
            it.currentSong = it.queue[0]
            var ls = []
            var texts = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]
            for (var i = 0; i < texts.length; i++)
                ls.push(line(i * 5, "第" + texts[i] + "句原文", "line " + (i + 1)))
            it.lyricLines = ls
            it.lyricIndex = 2
            it.statusText = ""
            tm.start()
        }
    }

    Timer {
        id: tm
        interval: 120
        repeat: true
        running: false
        onTriggered: {
            var it = ld.item
            if (!it) return
            var list = findByName(it, "gdPlayerLyricList")

            if (phase === 0) {
                console.log("--- ① 手势滚动开关 ---")
                ok(!!list, "找到歌词列表")
                ok(!!list && list.interactive === true, "interactive=true（可用手指拖动）")
                ok(!!list && list.flickableDirection === Flickable.VerticalFlick,
                   "只允许竖向滚动（flickableDirection=VerticalFlick）")
                ok(!!list && list.boundsBehavior === Flickable.StopAtBounds,
                   "边界不回弹（boundsBehavior=StopAtBounds）")
                // 先记录滚动前位置，再触发一次 flick
                yBefore = list.contentY
                console.log("     contentY before=" + yBefore.toFixed(1))
                list.flick(0, 600)
                phase = 1
                return
            }

            if (phase === 1) {
                // 只等一拍就让惯性停住，避免不同帧率下位移不确定
                if (list.moving || list.flicking) {
                    list.cancelFlick()
                    if (tickCount < 3) { tickCount++; return }
                }
                tickCount = 0
                yAfterFlick = list.contentY
                console.log("     contentY after=" + yAfterFlick.toFixed(1))
                ok(Math.abs(yAfterFlick - yBefore) > 15,
                   "flick 真的滚动了内容（位移 " + Math.round(yAfterFlick - yBefore) + "px）")
                ok(list.manualScroll === true,
                   "用户滚动后进入手动浏览（manualScroll=true）")

                // 手动浏览期间切句：高亮跟随，但列表不自动回中
                it.lyricIndex = 6
                phase = 2
                return
            }

            if (phase === 2) {
                var cur = curOrig(it)
                ok(!!cur && cur.text === "第七句原文",
                   "切句后高亮仍跟随（实际「" + (cur ? cur.text : "无") + "」）")
                ok(list.manualScroll === true, "手动浏览中 manualScroll 仍为 true")
                // 切句会让当前句 delegate 换字号（12/10 → 14/11），行高变化导致 contentY
                // 有小幅重排（实测约 20px）；关键是没有跳回「居中」位置（约 185）。
                var stabled = Math.abs(list.contentY - yAfterFlick) < 60
                var delta = centerDelta(cur, list)
                console.log("     contentY=" + list.contentY.toFixed(1) + " (flick 后 "
                            + yAfterFlick.toFixed(1) + "，居中时应约 185)；当前句中心偏差="
                            + delta.toFixed(1))
                ok(stabled, "手动浏览期间切句未跳回居中（contentY 仅因行高重排微动 "
                   + (list.contentY - yAfterFlick).toFixed(1) + "px）")
                ok(delta > 6, "当前句此时不在中间（还没到恢复时间，偏差 "
                   + delta.toFixed(1) + " > 6）")
                phase = 3
                return
            }

            if (phase === 3) {
                // 停手 3.5s 后自动回到当前句（等 3.8s 留余量）
                phase = 4
                tWait.start()
                return
            }

            if (phase === 4) return

            if (phase === 5) {
                var cur2 = curOrig(it)
                ok(list.manualScroll === false, "3.5s 无操作后退出手动浏览（manualScroll 复位）")
                var d2 = centerDelta(cur2, list)
                console.log("     恢复后当前句中心偏差 = " + d2.toFixed(1))
                ok(d2 <= 6, "恢复后当前句回到歌词框中间（偏差 " + d2.toFixed(1) + " ≤ 6）")
                ok(Math.abs(list.contentY - yAfterFlick) > 15,
                   "列表确实滚回（contentY 从 " + yAfterFlick.toFixed(1)
                   + " 变为 " + list.contentY.toFixed(1) + "）")
                console.log("SCROLL DONE pass=" + pass + " bad=" + bad)
                tm.stop()
                Qt.quit()
            }
        }
    }

    Timer {
        id: tWait
        interval: 3800
        running: false
        onTriggered: { phase = 5 }
    }
}

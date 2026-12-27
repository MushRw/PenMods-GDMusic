import QtQuick 2.12

// 播放页歌词探针（2026-12-27 改成参考原厂播放器的居中滚动歌词之后）
//
// 钉住 5 件事：
//   ① 当前句真的被高亮（text 跟 lyricIndex 走），字号 14（原厂 20 太大、旧版 12 太小）
//   ② 当前句稳定停在歌词框中线（参考原厂「当前句居中」）
//   ③ 上下句在同一列表里、但被淡出（opacity 0.40），不是旧版静态两行
//   ④ 切句后（lyricIndex 变）高亮与居中跟着换行
//   ⑤ 无歌词 / 状态文案时回落到空态文字，不残留列表
//
// ⚠️ 必须跨帧读：ListView 的当前项定位、delegate 样式重绑都发生在下一帧之后
//    （geom-queue 踩过「同帧读到旧布局」的假绿坑）。
Item {
    id: root
    width: 320
    height: 170

    property int bad: 0
    property int pass: 0
    property int step: 0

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

    function line(l, text, trans) {
        var o = { time: l, text: text }
        if (trans) o.trans = trans
        return o
    }

    // 当前句原文 Text（objectName 只挂在 isCur 上）
    function curOrig(it) { return findByName(it, "gdLyricCurOrig") }

    // 当前句（原文+译文整个 delegate）相对歌词框的垂直中心偏差。
    // ⚠️ 量的是 delegate 不是 cur Text：cur 只是块内上半截（下面还有译文），
    //    拿它自己算中心会永远偏上 7~9px（第一版就在这报了两个假 BAD）。
    function centerDelta(it, cur, list) {
        if (!cur || !list) return 9999
        var col = cur.parent
        var dlg = (col && col.parent) ? col.parent : cur
        var y = list.mapFromItem(dlg, 0, dlg.height / 2).y
        return Math.abs(y - list.height / 2)
    }

    // 找出任意一条「非当前句」的原文 Text（用来验证淡出，而不是全部一样亮）。
    // 跳过当前 delegate 本身 —— 它的译文跟原文在同一个块里，不能被当成「非当前句」。
    function anyOtherOrig(it, cur) {
        var list = findByName(it, "gdPlayerLyricList")
        if (!list) return null
        var content = list.contentItem
        if (!content) return null
        var curDlg = (cur && cur.parent && cur.parent.parent) ? cur.parent.parent : null
        for (var i = 0; i < content.children.length; i++) {
            var d = content.children[i]
            if (!d || d === curDlg || !d.children) continue
            // delegate = Item > Column > [原文 Text, 译文 Text]
            for (var j = 0; j < d.children.length; j++) {
                var col = d.children[j]
                if (!col || !col.children) continue
                for (var k = 0; k < col.children.length; k++) {
                    var t = col.children[k]
                    if (t && t.text !== undefined && t.text.length > 0
                            && t.font !== undefined) {
                        return t
                    }
                }
            }
        }
        return null
    }

    function run(it) {
        if (step === 0) {
            console.log("--- ① 8 句双语歌词，当前第 4 句（index=3）---")
            it.coverCollapsed = false    // 固定展开态：歌词框宽才是稳定的基准
            it.page = "player"
            it.queue = [{ id: "1", source: "netease", name: "夜曲", artist: "周杰伦" }]
            it.queueIndex = 0
            it.currentSong = it.queue[0]
            it.lyricLines = [
                line(0,  "第一句原文", "first line"),
                line(5,  "第二句原文", "second line"),
                line(10, "第三句原文", "third line"),
                line(15, "第四句原文", "fourth line"),
                line(20, "第五句原文", "fifth line"),
                line(25, "第六句原文", "sixth line"),
                line(30, "第七句原文", "seventh line"),
                line(35, "第八句原文", "eighth line")
            ]
            it.lyricIndex = 3
            it.statusText = ""
            step = 1
            return
        }
        if (step === 1) {
            var list = findByName(it, "gdPlayerLyricList")
            var cur = curOrig(it)
            ok(!!list, "找到歌词 ListView（gdPlayerLyricList）")
            ok(!!cur, "找到当前句原文（gdLyricCurOrig）")
            if (cur) {
                ok(cur.text === "第四句原文",
                   "当前句文字跟随 lyricIndex=3（实际「" + cur.text + "」）")
                ok(cur.font.pixelSize === 14,
                   "当前句字号 14（实际 " + cur.font.pixelSize + "，参考原厂 20 但缩小）")
                var c = String(cur.color).toLowerCase()
                ok(c.indexOf("509deb") >= 0,
                   "当前句原文用强调蓝（实际 " + c + "，参考原厂蓝色 #509DEB）")
                ok(cur.font.bold === true, "当前句加粗（与上下句区分）")
                if (list) {
                    var dy = centerDelta(it, cur, list)
                    console.log("     当前句中心偏差 = " + dy.toFixed(1) + "px")
                    ok(dy <= 6, "当前句停在歌词框垂直中间（偏差 " + dy.toFixed(1) + " ≤ 6px）")
                    ok(cur.width <= list.width + 0.5,
                       "当前句宽度不超出列表（" + Math.round(cur.width) + " ≤ " + Math.round(list.width) + "）")
                }
            }
            var other = anyOtherOrig(it, cur)
            ok(!!other, "列表里存在非当前句")
            if (other) {
                console.log("     非当前句「" + other.text + "」opacity=" + other.opacity
                            + " 字号=" + other.font.pixelSize)
                ok(other.opacity < 0.8, "非当前句淡出（opacity=" + other.opacity + " < 0.8）")
                ok(other.font.pixelSize < 14,
                   "非当前句字号更小（" + other.font.pixelSize + " < 14）")
            }
            // 当前句译文也应为高亮（11px）
            var tr = findByName(it, "gdLyricCurTrans")
            ok(!!tr && tr.text === "fourth line",
               "当前句译文已显示（" + (tr ? tr.text : "无") + "）")
            if (tr) ok(tr.font.pixelSize === 11, "译文 11px（实际 " + tr.font.pixelSize + "）")
            step = 2
            return
        }
        if (step === 2) {
            console.log("--- ② 切到第 6 句（lyricIndex=5）---")
            it.lyricIndex = 5
            step = 3
            return
        }
        if (step === 3) {
            var list2 = findByName(it, "gdPlayerLyricList")
            var cur2 = curOrig(it)
            ok(!!cur2 && cur2.text === "第六句原文",
               "切句后当前句换成第六句（实际「" + (cur2 ? cur2.text : "无") + "」）")
            if (list2 && cur2) {
                var dy2 = centerDelta(it, cur2, list2)
                console.log("     切句后中心偏差 = " + dy2.toFixed(1) + "px")
                ok(dy2 <= 6, "切句后仍停在中间（偏差 " + dy2.toFixed(1) + " ≤ 6px）")
                var tr2 = findByName(it, "gdLyricCurTrans")
                ok(!!tr2 && tr2.text === "sixth line",
                   "切句后译文同样跟上（" + (tr2 ? tr2.text : "无") + "）")
            }
            step = 4
            return
        }
        if (step === 4) {
            console.log("--- ③ 空态：无歌词 / 状态文案 ---")
            it.lyricLines = []
            it.lyricIndex = -1
            step = 5
            return
        }
        if (step === 5) {
            var empty = findByName(it, "gdLyricEmpty")
            ok(!!empty && empty.visible, "无歌词时显示空态文字")
            if (empty) ok(empty.text === "暂无歌词", "空态文字 = 暂无歌词（实际「" + empty.text + "」）")
            ok(curOrig(it) === null, "空态时没有残留的当前句高亮")
            it.statusText = "加载中…"
            it.lyricLines = [line(0, "不该显示", "should not show")]
            it.lyricIndex = 0
            step = 6
            return
        }
        if (step === 6) {
            var empty2 = findByName(it, "gdLyricEmpty")
            ok(!!empty2 && empty2.visible && empty2.text === "加载中…",
               "statusText 优先于歌词显示（实际「" + (empty2 ? empty2.text : "无") + "」）")
            ok(curOrig(it) === null, "状态文案期间不渲染歌词行")
            console.log("LYRIC DONE pass=" + pass + " bad=" + bad)
            Qt.quit()
        }
    }

    // 用定时器步进：每步间让出 ~80ms 让 ListView 完成布局/重绑
    Timer {
        id: tm
        interval: 80
        repeat: true
        running: true
        onTriggered: {
            var it = ld.item
            if (!it) return
            run(it)
        }
    }

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/main.qml"
        onStatusChanged: {
            if (status === Loader.Error) { console.log("LYRIC LOAD-ERROR"); Qt.quit(); }
        }
    }
}

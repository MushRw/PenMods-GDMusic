import QtQuick 2.12

// 播放页「封面 + 歌名收至侧边」探针（2026-12-27）
//
// 钉住 6 件事：
//   ① 展开态几何不变：左列 x=8（宽 68）、歌词列 x=84、歌词框 228 宽
//   ② 顶栏「收起」键存在、只在播放页显示、在顶栏内且不与其它键/标题重叠；标题不被挤截断
//   ③ 点收起键（走完整条链 btn.clicked → 信号 → controller）后：
//      左列滑出屏幕（right ≤ 0、opacity 0）、歌词列 x=8、歌词框 304 宽（增益 ≥ 60）
//   ④ 收起态左缘把手出现、宽 8 正好占 gap 不压歌词；点把手能把封面/歌名拉回来
//   ⑤ 展开后几何/按钮/把手全部还原
//   ⑥ coverCollapsed 持久化往返（saveSettings → loadSettings 读得回）
//
// ⚠️ 必须跨帧读：左列/歌词列 x 与 opacity 有 180ms 动画，每步等 4 拍（400ms）再量。
// ⚠️ 按钮用 findVisibleByName：TitleBar 被 10 个页面各实例化一次（见 geom-player 注释），
//    但只有播放页的 showActions=true ⇒ 只有播放页那个按钮 visible=true。
Item {
    id: root
    width: 320
    height: 170

    property int bad: 0
    property int pass: 0
    property int step: 0
    property int wait: 0
    property real expW: 0
    property var btn: null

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

    function findVisibleByName(obj, name) {
        if (!obj) return null
        for (var i = 0; i < obj.children.length; i++) {
            var c = obj.children[i]
            if (c.objectName === name && c.visible) return c
            var r = findVisibleByName(c, name)
            if (r) return r
        }
        return null
    }

    function rectOf(o) {
        if (!o) return null
        var p = o.mapToItem(root, 0, 0)
        return { x: p.x, y: p.y, w: o.width, h: o.height,
                 r: p.x + o.width, b: p.y + o.height }
    }

    function overlap(a, b) {
        if (!a || !b) return 0
        var ox = Math.min(a.r, b.r) - Math.max(a.x, b.x)
        var oy = Math.min(a.b, b.b) - Math.max(a.y, b.y)
        return (ox > 0 && oy > 0) ? Math.min(ox, oy) : 0
    }

    function show(tag, r) {
        if (!r) { console.log("     " + tag + " = MISSING"); return }
        console.log("     " + tag + ": x=" + Math.round(r.x) + " y=" + Math.round(r.y)
                    + " w=" + Math.round(r.w) + " h=" + Math.round(r.h)
                    + " right=" + Math.round(r.r))
    }

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/main.qml"
        onStatusChanged: {
            if (status === Loader.Error) { console.log("COLLAPSE LOAD-ERROR"); Qt.quit(); return }
            if (status !== Loader.Ready) return
            tick.start()
        }
    }

    Timer {
        id: tick
        interval: 100
        repeat: true
        running: false
        onTriggered: {
            var it = ld.item
            if (!it) return
            if (root.wait > 0) { root.wait--; return }

            if (root.step === 0) {
                console.log("=== ① 展开态（默认）===")
                // 设备上可能存着上次收起的状态；探针要的是确定性 ⇒ 内存里先置回展开
                it.coverCollapsed = false
                it.page = "player"
                it.currentSong = { id: "1", source: "netease", name: "夜曲", artist: "周杰伦" }
                it.lyricLines = [{ time: 0, text: "一群嗜血的蚂蚁 被腐肉所吸引" },
                                 { time: 5, text: "我面无表情 看孤独的风景" }]
                it.lyricIndex = 0
                it.duration = 225
                it.timePos = 72
                root.wait = 4
                root.step = 1
                return
            }

            if (root.step === 1) {
                var left  = rectOf(findByName(it, "gdPlayerLeft"))
                var mid   = rectOf(findByName(it, "gdPlayerMiddle"))
                var lyr   = rectOf(findByName(it, "gdPlayerLyricBox"))
                show("leftCol", left)
                show("middle ", mid)
                show("lyric  ", lyr)
                ok(!!left && Math.abs(left.x - 8) < 0.5 && Math.abs(left.w - 68) < 0.5,
                   "展开态左列 x=8 宽 68（实测 x=" + (left ? left.x : "?")
                   + " w=" + (left ? left.w : "?") + "）")
                ok(!!mid && Math.abs(mid.x - 84) < 0.5,
                   "展开态歌词列 x=84（实测 " + (mid ? mid.x : "?") + "）")
                ok(!!lyr && Math.abs(lyr.w - 228) < 0.5,
                   "展开态歌词框宽 228（实测 " + (lyr ? lyr.w : "?") + "）")
                root.expW = lyr ? lyr.w : 0

                // ---- 顶栏收起键 ----
                root.btn = findVisibleByName(it, "gdPlayerCollapseBtn")
                ok(!!root.btn, "找到可见的顶栏收起键（gdPlayerCollapseBtn）")
                if (root.btn) {
                    var br = rectOf(root.btn)
                    show("collapseBtn", br)
                    ok(root.btn.kind === "collapse",
                       "展开态图标为「收起」（kind=" + root.btn.kind + "）")
                    var tint0 = String(root.btn.tint).toLowerCase()
                    ok(tint0.indexOf("509deb") < 0,
                       "展开态按钮不用强调色（实际 " + tint0 + "）")
                    ok(br && br.x >= -0.5 && br.r <= 320.5 && br.y >= -0.5 && br.b <= 32.5,
                       "收起键在顶栏内（x=" + (br ? Math.round(br.x) : "?")
                       + ".." + (br ? Math.round(br.r) : "?") + "）")
                    var others = ["gdPlayerModeBtn", "gdPlayerDownloadBtn", "gdPlayerAddBtn",
                                  "gdPlayerQueueBtn"]
                    var hit = false
                    for (var i = 0; i < others.length; i++) {
                        var o = rectOf(findVisibleByName(it, others[i]))
                        if (overlap(br, o) > 0) {
                            hit = true
                            console.log("     与 " + others[i] + " 重叠 " + overlap(br, o))
                        }
                    }
                    ok(!hit, "收起键与模式/下载/加歌单/队列 四键都不重叠")
                }
                var title = findVisibleByName(it, "gdPlayerTitleText")
                ok(!!title, "找到顶栏标题")
                if (title) {
                    console.log("     标题 implicitWidth=" + Math.round(title.implicitWidth)
                                + " width=" + Math.round(title.width))
                    ok(title.implicitWidth <= title.width + 0.5,
                       "顶栏 6 个键之后标题仍完整显示「正在播放」（不被挤截断）")
                }
                var handle0 = findByName(it, "gdPlayerCollapseHandle")
                ok(!!handle0 && handle0.visible === false,
                   "展开态左缘把手不可见")

                // 点顶栏按钮（走完整信号链）
                if (root.btn) root.btn.clicked()
                root.wait = 4
                root.step = 2
                return
            }

            if (root.step === 2) {
                console.log("=== ② 收起态（点了顶栏收起键）===")
                ok(it.coverCollapsed === true, "coverCollapsed 变 true")
                var leftC  = findByName(it, "gdPlayerLeft")
                var midC   = rectOf(findByName(it, "gdPlayerMiddle"))
                var lyrC   = rectOf(findByName(it, "gdPlayerLyricBox"))
                var progC  = rectOf(findByName(it, "gdPlayerProgress"))
                show("leftCol", rectOf(leftC))
                show("middle ", midC)
                show("lyric  ", lyrC)
                ok(!!leftC && Math.abs(leftC.opacity) < 0.05,
                   "收起态左列淡出（opacity=" + (leftC ? leftC.opacity : "?") + "）")
                var lr = rectOf(leftC)
                ok(!!lr && lr.r <= 0.5,
                   "收起态左列整列滑出屏幕左侧（right=" + (lr ? Math.round(lr.r) : "?") + " ≤ 0）")
                ok(!!midC && Math.abs(midC.x - 8) < 0.5,
                   "收起态歌词列 x=8（贴左 gap，实测 " + (midC ? midC.x : "?") + "）")
                ok(!!lyrC && Math.abs(lyrC.w - 304) < 0.5,
                   "收起态歌词框宽 304（实测 " + (lyrC ? lyrC.w : "?") + "，期望 320-8-8）")
                if (lyrC) {
                    ok(lyrC.w - root.expW >= 60,
                       "收起换来更宽的歌词（+" + Math.round(lyrC.w - root.expW) + "px，期望 ≥ 60）")
                    ok(lyrC.r <= 320.5, "收起态歌词框不越右边界（right="
                       + Math.round(lyrC.r) + "）")
                    ok(overlap(lyrC, progC) === 0, "收起态歌词框仍不与底部条重叠")
                }
                ok(!!root.btn && root.btn.kind === "expand",
                   "收起态按钮图标切为「展开」（kind=" + (root.btn ? root.btn.kind : "?") + "）")
                if (root.btn) {
                    var tint1 = String(root.btn.tint).toLowerCase()
                    ok(tint1.indexOf("509deb") >= 0,
                       "收起态按钮用强调色高亮（实际 " + tint1 + "）")
                }

                // ---- 左缘把手 ----
                var handle = findByName(it, "gdPlayerCollapseHandle")
                ok(!!handle && handle.visible === true, "收起态左缘把手可见")
                var hbar = rectOf(findByName(it, "gdPlayerCollapseHandleBar"))
                var htap = rectOf(findByName(it, "gdPlayerCollapseHandleTap"))
                show("handleBar", hbar)
                show("handleTap", htap)
                ok(!!hbar && Math.abs(hbar.x) < 0.5 && Math.abs(hbar.w - 8) < 0.5,
                   "把手宽 8、贴屏幕左缘（x=" + (hbar ? hbar.x : "?")
                   + " w=" + (hbar ? hbar.w : "?") + "）")
                if (hbar && lyrC) {
                    ok(hbar.r <= lyrC.x + 0.5,
                       "把手正好占 gap，不压歌词（把手 right=" + Math.round(hbar.r)
                       + " 歌词 left=" + Math.round(lyrC.x) + "）")
                }
                if (hbar) {
                    ok(hbar.y >= 31.5 && hbar.b <= 134.5,
                       "把手只在内容区（y=" + Math.round(hbar.y) + ".." + Math.round(hbar.b)
                       + "，内容区 32..134）")
                }
                ok(!!htap && htap.w >= 20, "把手点击热区 ≥ 20px 宽（实测 "
                   + (htap ? Math.round(htap.w) : "?") + "）")

                // 点把手拉回来（走 MouseArea.clicked 信号）
                var tap = findByName(it, "gdPlayerCollapseHandleTap")
                if (tap) {
                    try { tap.clicked(null) } catch (e) {
                        console.log("     tap.clicked 抛错: " + e)
                    }
                }
                root.wait = 4
                root.step = 3
                return
            }

            if (root.step === 3) {
                console.log("=== ③ 点把手展开回来 ===")
                ok(it.coverCollapsed === false, "点把手后 coverCollapsed 变回 false")
                var leftE = rectOf(findByName(it, "gdPlayerLeft"))
                var midE  = rectOf(findByName(it, "gdPlayerMiddle"))
                var lyrE  = rectOf(findByName(it, "gdPlayerLyricBox"))
                show("leftCol", leftE)
                show("middle ", midE)
                ok(!!leftE && Math.abs(leftE.x - 8) < 0.5,
                   "展开态左列回到 x=8（实测 " + (leftE ? leftE.x : "?") + "）")
                ok(!!midE && Math.abs(midE.x - 84) < 0.5,
                   "歌词列回到 x=84（实测 " + (midE ? midE.x : "?") + "）")
                ok(!!lyrE && Math.abs(lyrE.w - 228) < 0.5,
                   "歌词框回到 228 宽（实测 " + (lyrE ? lyrE.w : "?") + "）")
                var hE = findByName(it, "gdPlayerCollapseHandle")
                ok(!!hE && hE.visible === false, "展开态把手重新隐藏")
                ok(!!root.btn && root.btn.kind === "collapse",
                   "按钮图标切回「收起」（kind=" + (root.btn ? root.btn.kind : "?") + "）")

                // ---- 持久化往返 ----
                console.log("=== ④ 持久化往返（saveSettings → loadSettings）===")
                try {
                    it.coverCollapsed = true
                    it.saveSettings()
                    it.coverCollapsed = false
                    it.loadSettings()
                    ok(it.coverCollapsed === true, "存 true 读回 true")
                    it.coverCollapsed = false
                    it.saveSettings()
                    it.loadSettings()
                    ok(it.coverCollapsed === false, "存 false 读回 false")
                } catch (e) {
                    ok(false, "持久化往返抛错: " + e)
                }

                console.log("COLLAPSE DONE pass=" + pass + " bad=" + bad)
                tick.stop()
                Qt.quit()
                return
            }
        }
    }
}

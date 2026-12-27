import QtQuick 2.12

// 播放页「封面 + 歌名收至侧边」探针（2026-12-27，2026-12-27 改版：只用左缘把手切换）
//
// 钉住 7 件事：
//   ① 展开态几何不变：左列 x=8（宽 68）、歌词列 x=84、歌词框 228 宽
//   ② 顶栏不再有收起键（gdPlayerCollapseBtn 不存在）；标题不被挤截断
//   ③ 左缘把手两态常驻：展开态也看得见、贴屏幕左缘占 8px gap、高 64 < 歌词框 102 且垂直居中、
//      左侧贴边为直角（圆角离屏：bar.x + radius ≤ 0）、不压歌词也不挡封面热区
//   ④ 点把手（展开态）→ 收起：左列滑出屏幕、歌词列 x=8、歌词框 304 宽、箭头朝右、热区扩到 24
//   ⑤ 点把手（收起态）→ 展开：几何还原、箭头朝左、热区收回 8
//   ⑥ 顶栏只剩 5 个键时标题更宽裕
//   ⑦ coverCollapsed 持久化往返（saveSettings → loadSettings 读得回）
//
// ⚠️ 必须跨帧读：左列/歌词列 x 与 opacity 有 180ms 动画，每步等 4 拍（400ms）再量。
Item {
    id: root
    width: 320
    height: 170

    property int bad: 0
    property int pass: 0
    property int step: 0
    property int wait: 0
    property real expW: 0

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
                    + " right=" + Math.round(r.r) + " bottom=" + Math.round(r.b))
    }

    // 把手通用断言（两态共用的部分）
    function checkHandle(it, stateName, lyr) {
        var handle = findByName(it, "gdPlayerCollapseHandle")
        ok(!!handle && handle.visible === true, stateName + "：左缘把手可见")
        var hbar = rectOf(findByName(it, "gdPlayerCollapseHandleBar"))
        var htap = rectOf(findByName(it, "gdPlayerCollapseHandleTap"))
        show("handleBar", hbar)
        show("handleTap", htap)
        ok(!!hbar && Math.abs(hbar.r - 8) < 0.5 && hbar.x <= 0.5,
           stateName + "：把手可见宽 8、贴屏幕左缘（x=" + (hbar ? hbar.x : "?")
           + " right=" + (hbar ? hbar.r : "?") + "）")
        ok(!!hbar && hbar.h > 0 && hbar.h < 102,
           stateName + "：把手高 " + (hbar ? hbar.h : "?") + " < 歌词框高 102")
        if (hbar && lyr) {
            ok(hbar.h <= lyr.h - 16,
               stateName + "：把手明显矮于歌词框（差 " + Math.round(lyr.h - hbar.h) + "px）")
            ok(Math.abs((hbar.y + hbar.b) / 2 - (lyr.y + lyr.b) / 2) <= 1,
               stateName + "：把手垂直居中于歌词框")
            ok(hbar.r <= lyr.x + 0.5,
               stateName + "：把手正好占 gap，不压歌词（把手 right=" + Math.round(hbar.r)
               + " 歌词 left=" + Math.round(lyr.x) + "）")
        }
        // 贴屏幕左侧为直角：左侧圆角半径整体落在屏幕外（x + radius ≤ 0）
        var barItem = findByName(it, "gdPlayerCollapseHandleBar")
        if (hbar && barItem) {
            ok(hbar.x + barItem.radius <= 0.5,
               stateName + "：贴屏幕的一侧无圆角（x+radius="
               + Math.round(hbar.x + barItem.radius) + " ≤ 0）")
        }
        return { handle: handle, hbar: hbar, htap: htap }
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
                var cover = rectOf(findByName(it, "gdPlayerCover"))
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

                // ---- 顶栏不再有收起键 ----
                var btn = findByName(it, "gdPlayerCollapseBtn")
                ok(btn === null, "顶栏收起键已移除（gdPlayerCollapseBtn 不存在）")
                var title = findVisibleByName(it, "gdPlayerTitleText")
                ok(!!title, "找到顶栏标题")
                if (title) {
                    console.log("     标题 implicitWidth=" + Math.round(title.implicitWidth)
                                + " width=" + Math.round(title.width))
                    ok(title.implicitWidth <= title.width + 0.5,
                       "顶栏 5 个键之后标题仍完整显示「正在播放」（不被挤截断）")
                }

                // ---- 展开态把手常驻 ----
                var h1 = checkHandle(it, "展开态", lyr)
                ok(!!h1.htap && Math.abs(h1.htap.w - 8) < 0.5,
                   "展开态把手热区收窄到 8（不挡封面点击，实测 "
                   + (h1.htap ? h1.htap.w : "?") + "）")
                if (h1.htap && cover) {
                    ok(overlap(h1.htap, cover) === 0,
                       "展开态把手热区不与封面热区重叠")
                }
                var arrow1 = findByName(it, "gdPlayerCollapseArrow")
                ok(!!arrow1 && arrow1.collapsed === false,
                   "展开态把手箭头朝左（collapsed=" + (arrow1 ? arrow1.collapsed : "?") + "）")

                // 点把手（展开态）→ 应收起
                var tap1 = findByName(it, "gdPlayerCollapseHandleTap")
                if (tap1) {
                    try { tap1.clicked(null) } catch (e) { console.log("     tap.clicked 抛错: " + e) }
                }
                root.wait = 4
                root.step = 2
                return
            }

            if (root.step === 2) {
                console.log("=== ② 收起态（点左缘把手）===")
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

                var h2 = checkHandle(it, "收起态", lyrC)
                ok(!!h2.htap && h2.htap.w >= 20,
                   "收起态把手热区扩到 ≥20px（实测 " + (h2.htap ? Math.round(h2.htap.w) : "?") + "）")
                var arrow2 = findByName(it, "gdPlayerCollapseArrow")
                ok(!!arrow2 && arrow2.collapsed === true,
                   "收起态把手箭头朝右（collapsed=" + (arrow2 ? arrow2.collapsed : "?") + "）")

                // 再点把手 → 应展开回来
                var tap2 = findByName(it, "gdPlayerCollapseHandleTap")
                if (tap2) {
                    try { tap2.clicked(null) } catch (e) { console.log("     tap2.clicked 抛错: " + e) }
                }
                root.wait = 4
                root.step = 3
                return
            }

            if (root.step === 3) {
                console.log("=== ③ 再点把手展开回来 ===")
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
                var h3 = checkHandle(it, "还原展开态", lyrE)
                ok(!!h3.htap && Math.abs(h3.htap.w - 8) < 0.5,
                   "还原后把手热区收回 8（实测 " + (h3.htap ? h3.htap.w : "?") + "）")
                var arrow3 = findByName(it, "gdPlayerCollapseArrow")
                ok(!!arrow3 && arrow3.collapsed === false,
                   "箭头切回朝左（collapsed=" + (arrow3 ? arrow3.collapsed : "?") + "）")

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

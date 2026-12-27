import QtQuick 2.12

// 收起/展开两态截图（2026-12-27 排版目视用）
Item {
    id: root
    width: 320
    height: 170

    property int step: 0
    property var r: null

    function setup(r) {
        r.coverCollapsed = false
        r.currentSong = { id: "1", source: "netease", name: "夜曲", artist: "周杰伦" }
        r.duration = 225
        r.timePos = 72
        r.lyricLines = [
            { time: 0,  text: "一群嗜血的蚂蚁 被腐肉所吸引", trans: "A swarm of bloodthirsty ants drawn by rotting flesh" },
            { time: 20, text: "我面无表情 看孤独的风景", trans: "Expressionless, I watch the lonely scenery" },
            { time: 40, text: "失去你 爱恨开始分明", trans: "Losing you, love and hate begin to blur" },
            { time: 60, text: "失去你 还有什么事好关心", trans: "Losing you, what else is worth caring about" }
        ]
        r.lyricIndex = 1
        r.page = "player"
    }

    function grab(name) {
        r.grabToImage(function(res) {
            console.log("SHOT " + name + " saved=" + res.saveToFile(name))
            root.advance()
        })
    }

    function advance() {
        if (step === 1) {
            step = 2
            r.coverCollapsed = true
            t2.restart()
        } else {
            console.log("SHOT done")
            Qt.quit()
        }
    }

    Loader {
        id: ld
        source: "file:///userdisk/PenMods/plugins/gdmusic/qml/main.qml"
        onStatusChanged: {
            if (status === Loader.Error) { console.log("SHOT LOAD-ERROR"); Qt.quit(); return }
            if (status !== Loader.Ready) return
            root.r = ld.item
            root.setup(root.r)
            t1.restart()
        }
    }

    Timer {
        id: t1; interval: 400; running: false
        onTriggered: { root.step = 1; root.grab("/tmp/gd_collapse_expanded.png") }
    }
    Timer {
        id: t2; interval: 500; running: false
        onTriggered: root.grab("/tmp/gd_collapse_collapsed.png")
    }
}

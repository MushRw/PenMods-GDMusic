import QtQuick 2.12
import ".."

// 播放控制按钮（Canvas 绘制，避免依赖字体里的特殊符号）
Rectangle {
    id: btn
    // 36×32（原 34×30）。播放页背景是纯色 bg，按钮原来完全没有背景 ——
    // 用户看不出可点范围的边界，只能凭感觉落指；补上底色 + 描边把边界画出来。
    width: 36
    height: 32
    radius: Theme.radius
    // 主按钮（播放页的播放/暂停）：实心强调色底 + 白图标，让视觉焦点落在"最常按的那一个"上。
    // 其余按钮保持半透明玻璃底（card + line 描边），主次一眼可分。
    property bool primary: false
    color: area.pressed ? (btn.primary ? Theme.accentPress : Theme.line)
                        : (btn.primary ? Theme.accent : Theme.card)
    border.color: btn.primary ? Qt.rgba(1, 1, 1, 0.22) : Theme.line
    border.width: 1

    property string kind: "play"        // play | pause | prev | next | download | queue | plus | modeOrder | modeLoop | modeSingle | modeShuffle | collapse | expand
    property color tint: Theme.text
    // 画布尺寸。默认 20（播放页 36×32 用），顶栏按钮只有 30×28 ⇒ 传 16 与同排其它图标一致。
    // ⚠️ 所有绘制坐标都按 20×20 写死，所以画布变小必须**等比缩放**，否则图形会溢出画布
    //    （被裁掉一角，看起来像图标画坏了）。用 scale 而不是重写坐标：
    //    图标路径只有一份，改一处尺寸不用把 7 个分支的坐标全部重算。
    property real iconSize: 20
    signal clicked()

    Canvas {
        id: cv
        anchors.centerIn: parent
        width: 20
        height: 20
        // 缩放比：iconSize=20 时是 1（原样），iconSize=16 时是 0.8
        scale: btn.iconSize / 20

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = btn.tint;
            ctx.strokeStyle = btn.tint;
            ctx.lineWidth = 2;
            ctx.lineCap = "round";

            var k = btn.kind;
            if (k === "play") {
                ctx.beginPath();
                ctx.moveTo(6, 3.5);
                ctx.lineTo(16, 10);
                ctx.lineTo(6, 16.5);
                ctx.closePath();
                ctx.fill();
            } else if (k === "pause") {
                ctx.fillRect(6, 3.5, 3.2, 13);
                ctx.fillRect(11, 3.5, 3.2, 13);
            } else if (k === "prev") {
                ctx.fillRect(4.5, 3.5, 2.6, 13);
                ctx.beginPath();
                ctx.moveTo(16, 3.5);
                ctx.lineTo(8, 10);
                ctx.lineTo(16, 16.5);
                ctx.closePath();
                ctx.fill();
            } else if (k === "next") {
                ctx.beginPath();
                ctx.moveTo(4, 3.5);
                ctx.lineTo(12, 10);
                ctx.lineTo(4, 16.5);
                ctx.closePath();
                ctx.fill();
                ctx.fillRect(12.9, 3.5, 2.6, 13);
            } else if (k === "download") {
                // 向下箭头 + 一条承接线（表示落到本地存储）
                ctx.strokeStyle = btn.tint;
                ctx.beginPath();
                ctx.moveTo(10, 3.5); ctx.lineTo(10, 12);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(6, 8.5); ctx.lineTo(10, 12.5); ctx.lineTo(14, 8.5);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(4.5, 15.5); ctx.lineTo(15.5, 15.5);
                ctx.stroke();
            } else if (k === "queue") {
                // 三条横线 = 播放队列。放在 y=5.5/10/14.5 而不是更密：20px 的画布上
                // 三条线若挤得太近，在 320×170 的小屏上会糊成一坨看不出是列表。
                ctx.strokeStyle = btn.tint;
                ctx.beginPath();
                ctx.moveTo(4.5, 5.5);  ctx.lineTo(15.5, 5.5);
                ctx.moveTo(4.5, 10);   ctx.lineTo(15.5, 10);
                ctx.moveTo(4.5, 14.5); ctx.lineTo(15.5, 14.5);
                ctx.stroke();
            } else if (k === "plus") {
                // 十字（加入歌单）。用 Canvas 而不是 Text "＋"：设备字体里全角符号
                // 不一定有字形，缺字形就是一块豆腐；图形则永远画得出来。
                ctx.strokeStyle = btn.tint;
                ctx.beginPath();
                ctx.moveTo(10, 4.5); ctx.lineTo(10, 15.5);
                ctx.moveTo(4.5, 10); ctx.lineTo(15.5, 10);
                ctx.stroke();
            } else if (k === "modeOrder") {
                // 顺序播放：一条向右的箭头 + 末端竖线（放到末尾就停）
                ctx.beginPath();
                ctx.moveTo(4, 10); ctx.lineTo(13, 10);
                ctx.moveTo(10.5, 7.5); ctx.lineTo(13, 10); ctx.lineTo(10.5, 12.5);
                ctx.moveTo(16, 6.5); ctx.lineTo(16, 13.5);
                ctx.stroke();
            } else if (k === "modeLoop") {
                // 列表循环：上箭头向右、下箭头向左，围成环
                ctx.beginPath();
                ctx.moveTo(4.5, 6.5); ctx.lineTo(15.5, 6.5);
                ctx.moveTo(13, 4.5); ctx.lineTo(15.5, 6.5); ctx.lineTo(13, 8.5);
                ctx.moveTo(15.5, 13.5); ctx.lineTo(4.5, 13.5);
                ctx.moveTo(7, 11.5); ctx.lineTo(4.5, 13.5); ctx.lineTo(7, 15.5);
                ctx.stroke();
            } else if (k === "modeSingle") {
                // 单曲循环：上下两条循环箭头 + 中间一个清晰的 "1"（不加底线：16px 下会糊成一团）
                ctx.beginPath();
                ctx.moveTo(4.5, 4); ctx.lineTo(15.5, 4);
                ctx.moveTo(13, 2.3); ctx.lineTo(15.5, 4); ctx.lineTo(13, 5.7);
                ctx.moveTo(15.5, 16); ctx.lineTo(4.5, 16);
                ctx.moveTo(7, 14.3); ctx.lineTo(4.5, 16); ctx.lineTo(7, 17.7);
                ctx.stroke();
                ctx.beginPath();
                ctx.moveTo(8.8, 8.6); ctx.lineTo(10.4, 7.2); ctx.lineTo(10.4, 12.6);
                ctx.stroke();
            } else if (k === "modeShuffle") {
                // 随机播放：两条交叉的箭头
                ctx.beginPath();
                ctx.moveTo(4, 5.5);
                ctx.bezierCurveTo(9, 5.5, 11, 14.5, 16, 14.5);
                ctx.moveTo(13.6, 12.6); ctx.lineTo(16, 14.5); ctx.lineTo(13.6, 16.2);
                ctx.moveTo(4, 14.5);
                ctx.bezierCurveTo(9, 14.5, 11, 5.5, 16, 5.5);
                ctx.moveTo(13.6, 3.8); ctx.lineTo(16, 5.5); ctx.lineTo(13.6, 7.4);
                ctx.stroke();
            } else if (k === "collapse") {
                // 收起侧栏：左侧一个「[」形侧栏框 + 指向框内的左箭头。
                // 为什么不用「竖线 + 左箭头」（|←）：和模式键「顺序播放」的 →| 是镜像，
                // 16px 下两枚灰色图标并排容易看混 —— 框形轮廓能一眼和模式键区分开。
                ctx.beginPath();
                ctx.moveTo(9.5, 4); ctx.lineTo(4.5, 4); ctx.lineTo(4.5, 16); ctx.lineTo(9.5, 16);
                ctx.moveTo(15.5, 10); ctx.lineTo(8.5, 10);
                ctx.moveTo(11, 7.5); ctx.lineTo(8.5, 10); ctx.lineTo(11, 12.5);
                ctx.stroke();
            } else if (k === "expand") {
                // 展开侧栏：同样的「[」形侧栏框 + 指向框外的右箭头（封面/歌名从左侧滑回来）
                ctx.beginPath();
                ctx.moveTo(9.5, 4); ctx.lineTo(4.5, 4); ctx.lineTo(4.5, 16); ctx.lineTo(9.5, 16);
                ctx.moveTo(8.5, 10); ctx.lineTo(15.5, 10);
                ctx.moveTo(13, 7.5); ctx.lineTo(15.5, 10); ctx.lineTo(13, 12.5);
                ctx.stroke();
            }
        }
    }

    // kind / tint 变化时重绘
    onKindChanged: cv.requestPaint()
    onTintChanged: cv.requestPaint()
    Component.onCompleted: cv.requestPaint()

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: btn.clicked()
    }
}

pragma Singleton
import QtQuick 2.12

// 配色对齐系统设计令牌（YColors）：蓝 #509DEB、绿 #13B876、橙 #FF8B20、红 #F03043。
// 表面层用**半透明白**叠在深色渐变底上，而不是不透明灰蓝块 —— 这是"通透感"的来源：
// 卡片会透出底色的冷暖变化，叠得越多越亮，边界用白色细描边而不是实线。
QtObject {
    // 底：从上到下的深色渐变（各页根节点 gradient 直接用这三个值）
    readonly property color bgTop:    "#243653"
    readonly property color bgMid:    "#141E2D"
    readonly property color bgBottom: "#0A0E15"
    readonly property color bg:       "#10151E"   // 实底兜底（浮层/内嵌面板）

    // 表面：白底带 alpha，靠叠层与描边出层次
    readonly property color card:   "#1AFFFFFF"   // 10% 白
    readonly property color cardHi: "#2EFFFFFF"   // 18% 白
    readonly property color line:   "#38FFFFFF"   // 22% 白：细分隔/描边
    readonly property color hairline: "#16FFFFFF" // 8.6% 白：卡片描边/弱分隔（比 line 更轻）
    readonly property color rowEven: "#0DFFFFFF"  // 5% 白：列表偶数行
    readonly property color rowOdd:  "#00000000"  // 透明：列表奇数行（让渐变底透出来）
    readonly property color popup:  "#F2131722"   // 浮层（近实底，保证文字可读）
    readonly property color toast:  "#ED12161F"

    readonly property color text:      "#F5F8FD"
    readonly property color textSub:   "#AEB9CA"
    readonly property color accent:    "#509DEB"
    readonly property color accentPress: "#3F86D8"   // 主按钮按下态（比 accent 深一档）
    readonly property color accent2:   "#13B876"
    readonly property color warn:      "#FF8B20"
    readonly property color danger:    "#F03043"

    readonly property int pxSmall:  10
    readonly property int pxNormal: 12
    readonly property int pxTitle:  15
    readonly property int pxBig:    17

    readonly property int radius:   5
}

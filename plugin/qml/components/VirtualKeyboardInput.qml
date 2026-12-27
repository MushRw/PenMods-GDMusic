import QtQuick 2.12

// 宿主输入框桥接（兼容两代宿主 API）
//
// 新宿主（PenMods 165e533+ / d77ef5a）：根上下文注册了全局 `inputPage` 单例服务 ——
//   宿主只维护一个 YInputPage 实例（关闭仅隐藏、下次打开清空并复位滚动），
//   自动遵循 keyBoard.keyboardLayout（native/compact），并自动维护
//   keyBoard.inputPageShowing / keyBoard.autoSendScan。插件直接 open 即可。
// 老宿主：没有 `inputPage` context property，回退到原来的做法（qmlCreateComponent
//   拿 YInputPage 组件、incubateObject 建一次、关闭只隐藏、手工维护 inputPageShowing）。
//
// 两条路径对外都是 open(prefill) + accepted(string) / dismissed() 信号，
// 调用方（main.qml 的 keyboard.*）不需要关心宿主版本。
Item {
    id: helper

    property string initialText: ""

    // 宿主全局输入框服务；老宿主上为 null（走 legacy 分支）。
    // 写成属性而不是在 open() 里裸读：老宿主上 typeof 保护只在这里求值，
    // 探针也能直接注入替身对象来验证新路径。
    property var hostInputPage: detectHostInputPage()

    // ---- legacy（老宿主）：已创建好的键盘页实例（常驻；插件卸载时随父项销毁）----
    property var keyboardPage: null
    property var keyboardComponent: null
    property bool creating: false

    signal accepted(string content)
    signal dismissed()

    function detectHostInputPage() {
        // 老宿主没有 inputPage：typeof 对未声明标识符是安全的（与现有 qmlCreateComponent 探测同理）
        if (typeof inputPage === "undefined" || !inputPage) return null
        return inputPage
    }

    function open(prefill) {
        if (prefill !== undefined && prefill !== null) initialText = String(prefill)
        var host = hostInputPage
        if (host && typeof host.open === "function") {
            // 新宿主：单次回调按本次 open 绑定。若已有别的调用方开着输入框，
            // 宿主会先回调上一家的 onDismissed 再切过来，与本封装原来的“后开覆盖”语义一致。
            // allowEmpty=true：本插件允许确认空文本，空值校验交给业务层
            //   （apiBase 清空=恢复直连、空歌单名由 createPlaylist 报 E_NAME…）。
            host.open({
                text: initialText,
                allowEmpty: true,
                onAccepted: function(text) { helper.accepted(text) },
                onDismissed: function() { helper.dismissed() }
            })
            return
        }
        openLegacy()
    }

    // ---------- 老宿主回退路径（保持不变）----------
    function openLegacy() {
        if (typeof qmlCreateComponent !== "function") {
            console.warn("qmlCreateComponent not available")
            return
        }
        if (keyboardPage) {
            helper.showKeyboard()
            return
        }
        if (creating) return
        creating = true

        var component = keyboardComponent
        if (!component) {
            component = qmlCreateComponent("YInputPage")
            if (!component) { creating = false; return }
            keyboardComponent = component
        }

        function createInstance() {
            if (!helper.creating) return
            var incubator = component.incubateObject(helper.parent)
            if (incubator.status !== Component.Ready) {
                incubator.onStatusChanged = function() {
                    if (incubator.status === Component.Ready)
                        helper.inputPageCreated(incubator.object)
                    else if (incubator.status === Component.Error) {
                        helper.creating = false
                        console.warn("VirtualKeyboardInput: incubate failed")
                    }
                }
                return
            }
            helper.inputPageCreated(incubator.object)
        }

        if (component.status === Component.Ready) {
            createInstance()
        } else if (component.status === Component.Loading) {
            component.statusChanged.connect(function onStatusChanged() {
                if (component.status === Component.Loading) return
                component.statusChanged.disconnect(onStatusChanged)
                if (component.status === Component.Ready) createInstance()
                else {
                    helper.creating = false
                    console.warn("VirtualKeyboardInput: component error:",
                                 component.errorString())
                }
            })
        } else {
            creating = false
            console.warn("VirtualKeyboardInput: component error:",
                         component.errorString())
        }
    }

    function inputPageCreated(page) {
        if (!helper.creating) {
            page.destroy()
            return
        }
        creating = false
        keyboardPage = page
        // 只隐藏不销毁：YPage 默认返回/确认后会 destroy，复用必须关掉
        page.destroyOnBack = false
        page.backButtonClicked.connect(function() {
            helper.hideKeyboard()
            helper.dismissed()
        })
        page.inputFinished.connect(function(content) {
            helper.hideKeyboard()
            helper.accepted(content)
        })
        helper.showKeyboard()
    }

    function showKeyboard() {
        var page = keyboardPage
        if (!page) return
        page.resetInput(helper.initialText)
        page.show()
        qmlGlobal.inputPageShowing = true
    }

    function hideKeyboard() {
        qmlGlobal.inputPageShowing = false
        if (keyboardPage)
            keyboardPage.visible = false
    }

    Component.onDestruction: {
        // 页面是 helper.parent 的子项，父项销毁时随之销毁；这里只断开引用
        keyboardPage = null
        keyboardComponent = null
    }
}

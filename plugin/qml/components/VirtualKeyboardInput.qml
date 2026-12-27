import QtQuick 2.12

// 封装宿主 YInputPage 的弹出输入框（依赖 qmlCreateComponent / qmlGlobal.inputPageShowing）
//
// 复用同一个页面实例：宿主 YInputPage 构造一次要建 4 套字符键盘 + Rime 会话，
// 每次 open() 都 Qt.createComponent + incubateObject 再 todoDestroy 会让每次弹键盘
// 都重新加载整套 UI（明显卡顿/闪烁）。这里组件和页面都只建一次，关闭时仅隐藏，
// 下次 open() 走 resetInput() 清空内容并把滚动复位到最上端。
Item {
    id: helper

    property string initialText: ""
    // 已创建好的键盘页实例（常驻；插件卸载时随父项销毁）
    property var keyboardPage: null
    property var keyboardComponent: null
    property bool creating: false

    signal accepted(string content)
    signal dismissed()

    function open(prefill) {
        if (prefill !== undefined && prefill !== null) initialText = String(prefill)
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

import Foundation

/// English, Korean and Chinese, following the language of macOS
enum Text {
    static let index: Int = {
        let code = Locale.preferredLanguages.first ?? "en"
        return code.hasPrefix("ko") ? 1 : code.hasPrefix("zh") ? 2 : 0
    }()
    private static func t(_ s: String...) -> String { s[index] }

    static let copy = t("Enter the same values as on Windows, and keep your mouse at the same DPI and polling rate",
                        "윈도우에서 쓰던 값을 그대로 고르세요\n마우스 DPI와 폴링률도 윈도우와 같아야 합니다",
                        "请选择与 Windows 相同的数值，鼠标 DPI 和回报率也要保持一致")
    static let speed = t("Pointer speed", "포인터 속도", "指针速度")
    static let precision = t("Enhance pointer precision", "포인터 정확도 향상", "提高指针精确度")
    static let scale = t("Windows display scale", "윈도우 화면 배율", "Windows 显示缩放")
    static let login = t("Open at login", "로그인할 때 열기", "登录时打开")
    static let quit = t("Quit", "종료", "退出")
    static let rate = t("Polling rate", "폴링률", "回报率")
    static let noMouse = t("No mouse connected", "연결된 마우스 없음", "未连接鼠标")

    static let permissions = t("Two permissions to turn on", "권한 두 가지를 켜 주세요", "请开启两项权限")
    static let accessibility = t("Accessibility", "손쉬운 사용", "辅助功能")
    static let accessibilityWhy = t("To move the cursor", "커서를 옮기는 데 씁니다", "用于移动光标")
    static let input = t("Input Monitoring", "입력 모니터링", "输入监控")
    static let inputWhy = t("To read mouse movement. Keys are never read", "마우스 움직임만 읽고 키보드는 읽지 않습니다", "仅读取鼠标移动，不读取键盘")
    static let open = t("Open Settings", "설정 열기", "打开设置")
    static let on = t("On", "켜짐", "已开启")
}

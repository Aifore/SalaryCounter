import AppKit
import SwiftUI

@main
struct DesktopPetChecks {
    @MainActor
    static func main() {
        checkDailyProgressAndAnimation()
        let preview = ImageRenderer(content: VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PiggyBankFigure(progress: 0, filled: false)
                PiggyBankFigure(progress: 0.3, filled: true)
                PiggyBankFigure(progress: 0.8, filled: true)
                PiggyBankFigure(progress: 0.5, filled: true, isPet: true).rotationEffect(.degrees(3), anchor: .bottom)
                PiggyBankFigure(progress: 1, filled: true, isPet: true, eyesClosed: true)
            }
            YearBonusSection(monthlySalary: 10000, bonusMonths: 3, currencySymbol: "¥", decimals: 2, now: Date())
                .frame(width: 298)
        }.padding(12).background(Color.white))
        preview.scale = 2
        let png = NSBitmapImageRep(cgImage: preview.cgImage!).representation(using: .png, properties: [:])!
        var text = Substring(png.base64EncodedString())
        while !text.isEmpty { print("PNG:" + text.prefix(2000)); text = text.dropFirst(2000) }
        checkPixelPig()

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        checkClickAndDrag()
        let defaults = UserDefaults.standard
        let keys = [
            "desktopPetShown", "NSWindow Frame SalaryCounterDesktopPet",
            "desktopWindowShown", "NSWindow Frame SalaryCounterDesktopWindow",
        ]
        let saved = keys.map { defaults.object(forKey: $0) }
        let controller = DesktopPetController.shared

        defer {
            controller.hide()
            DesktopWindowController.shared.hide()
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }

        controller.show()
        guard let panel = app.windows.first(where: { $0.title == "小猪桌宠" && $0.isVisible }) else {
            fatalError("Desktop pet did not open")
        }
        precondition(!panel.isOpaque && panel.backgroundColor == .clear)
        precondition(panel.level == .floating && panel.isMovableByWindowBackground)
        precondition(panel.frame.size == NSSize(width: 108, height: 112))
        precondition(SettingsStore.shared.desktopPetShown)
        precondition(defaults.bool(forKey: "desktopPetShown"))
        if NSScreen.screens.isEmpty {
            print("screen placement check skipped: no display available")
        } else {
            precondition(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
        }

        controller.show()
        precondition(app.windows.filter { $0.title == "小猪桌宠" && $0.isVisible }.count == 1)

        controller.toggle()
        precondition(!panel.isVisible && !SettingsStore.shared.desktopPetShown)
        precondition(!defaults.bool(forKey: "desktopPetShown"))

        controller.toggle()
        precondition(app.windows.contains { $0.title == "小猪桌宠" && $0.isVisible })
        precondition(SettingsStore.shared.desktopPetShown)
        controller.hide()

        checkPosition(
            title: "小猪桌宠", autosaveName: "SalaryCounterDesktopPet",
            show: controller.show, hide: controller.hide
        )
        let window = DesktopWindowController.shared
        checkPosition(
            title: "工资桌面窗口", autosaveName: "SalaryCounterDesktopWindow",
            show: window.show, hide: window.hide
        )
        print("desktop pet checks passed")
    }

    /// 收起再打开：露出一部分的位置要记住，跑到屏幕外的位置要拉回来。
    @MainActor
    static func checkPosition(title: String, autosaveName: String, show: () -> Void, hide: () -> Void) {
        guard let visible = NSScreen.main?.visibleFrame else {
            print("position check skipped for \(title): no display available")
            return
        }
        func panel() -> NSWindow {
            guard let found = NSApp.windows.first(where: { $0.title == title && $0.isVisible }) else {
                fatalError("\(title) did not open")
            }
            return found
        }

        show()
        let partlyOff = NSPoint(x: visible.maxX - 60, y: visible.midY.rounded())
        panel().setFrameOrigin(partlyOff)
        precondition(panel().frameAutosaveName == autosaveName)
        hide()
        precondition(!NSApp.windows.contains { $0.title == title && $0.isVisible })
        show()
        precondition(panel().frame.origin == partlyOff, "\(title) moved to \(panel().frame)")
        // 重新打开之后仍然要能继续记住位置
        precondition(panel().frameAutosaveName == autosaveName)

        panel().setFrameOrigin(NSPoint(x: visible.maxX + 5_000, y: visible.midY.rounded()))
        hide()
        show()
        precondition(visible.contains(panel().frame), "\(title) stayed off screen at \(panel().frame)")
        hide()
    }

    @MainActor
    static func checkClickAndDrag() {
        let view = DesktopPetInteractionView()
        var touches = 0
        view.onPet = { touches += 1 }

        func event(_ type: NSEvent.EventType, x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: 10), modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0,
                clickCount: 1, pressure: 1
            )!
        }

        view.mouseDown(with: event(.leftMouseDown, x: 10))
        view.mouseUp(with: event(.leftMouseUp, x: 10))
        precondition(touches == 1)

        view.mouseDown(with: event(.leftMouseDown, x: 10))
        view.mouseDragged(with: event(.leftMouseDragged, x: 11))
        view.mouseUp(with: event(.leftMouseUp, x: 11))
        precondition(touches == 2)

        view.mouseDown(with: event(.leftMouseDown, x: 10))
        view.mouseDragged(with: event(.leftMouseDragged, x: 20))
        view.mouseUp(with: event(.leftMouseUp, x: 20))
        precondition(touches == 2)
        precondition(view.menu(for: event(.rightMouseDown, x: 10))?.items.first?.title == "收起小猪桌宠")
    }

    /// 把小猪真的画出来，逐格核对颜色。
    @MainActor
    static func checkPixelPig() {
        // 画进固定的 sRGB 画布再读字节，不受显示器和图片自带色彩空间的影响
        func render(progress: Double, isPet: Bool, eyesClosed: Bool) -> [UInt8] {
            let renderer = ImageRenderer(content: PiggyBankFigure(
                progress: progress, filled: true, isPet: isPet, eyesClosed: eyesClosed
            ))
            guard let image = renderer.cgImage else { fatalError("the pig did not render") }
            precondition(image.width == 84 && image.height == 72, "rendered \(image.width)x\(image.height)")
            var bytes = [UInt8](repeating: 0, count: 84 * 72 * 4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(
                    data: buffer.baseAddress, width: 84, height: 72, bitsPerComponent: 8, bytesPerRow: 84 * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )!
                context.draw(image, in: CGRect(x: 0, y: 0, width: 84, height: 72))
            }
            return bytes
        }
        func check(_ bytes: [UInt8], _ pixel: PixelPig.Pixel, _ hex: UInt32, _ progress: Double) {
            // 每格 3 x 3，取中间那个像素
            let start = ((pixel.y * 3 + 1) * 84 + pixel.x * 3 + 1) * 4
            let actual = bytes[start..<start + 4].map(Int.init)
            let expected = [Int(hex >> 16 & 0xFF), Int(hex >> 8 & 0xFF), Int(hex & 0xFF), 255]
            precondition(zip(actual, expected).allSatisfy { abs($0 - $1) <= 4 },
                         "\(actual) instead of \(expected) at \(pixel.x),\(pixel.y) for \(progress)")
        }

        for (isPet, eyesClosed) in [(false, false), (true, false), (true, true)] {
            let sprite = PixelPig.sprite(.init(isPet: isPet, hasCoin: !isPet, eyesClosed: eyesClosed))
            precondition(sprite.litCount(progress: 0) == 0 && sprite.litCount(progress: -1) == 0)
            precondition(sprite.litCount(progress: .nan) == 0)
            precondition(sprite.litCount(progress: 1) == sprite.fillable.count)
            precondition(sprite.litCount(progress: 2) == sprite.fillable.count)
            for progress in [0, 0.4, 1] {
                let image = render(progress: progress, isPet: isPet, eyesClosed: eyesClosed)
                let lit = sprite.litCount(progress: progress)
                for (index, pixel) in sprite.fillable.enumerated() {
                    check(image, pixel, index < lit ? pixel.lit : pixel.empty, progress)
                }
                for pixel in sprite.fixed { check(image, pixel, pixel.lit, progress) }
            }
        }
    }

    static func checkDailyProgressAndAnimation() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let noon = calendar.date(from: DateComponents(year: 2026, month: 11, day: 13, hour: 12))!
        var settings = SalarySettings()
        settings.lunchEnabled = false
        settings.startMinutes = 9 * 60
        settings.endMinutes = 17 * 60
        let daily = SalaryCalculator(settings: settings, calendar: calendar).snapshot(at: noon)
        precondition(daily.progress == 3.0 / 8)

        settings.bonusMonths = 12
        let withBonus = SalaryCalculator(settings: settings, calendar: calendar).snapshot(at: noon)
        precondition(withBonus.progress == daily.progress && withBonus.todayEarned == daily.todayEarned)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: noon))!
        precondition(SalaryCalculator(settings: settings, calendar: calendar).snapshot(at: tomorrow).progress == 0)

        let touch = Date(timeIntervalSinceReferenceDate: 100)
        let now = touch.addingTimeInterval(0.25)
        let happy = DesktopPetPose(date: now, touchedAt: touch, status: .working, reduceMotion: false)
        precondition(happy.lift > 0 && happy.heartOpacity > 0)
        let settled = DesktopPetPose(date: touch.addingTimeInterval(2), touchedAt: touch, status: .working, reduceMotion: false)
        precondition(settled.lift == 0 && settled.heartOpacity == 0)
        let resting = DesktopPetPose(date: now, touchedAt: nil, status: .lunch, reduceMotion: false)
        precondition(resting.eyesClosed && resting.sway == 0)
        let quiet = DesktopPetPose(date: now, touchedAt: touch, status: .working, reduceMotion: true)
        precondition(quiet.lift == 0 && quiet.breath == 0 && quiet.sway == 0 && quiet.heartRise == 0)
        precondition(quiet.heartOpacity > 0)
        let quietSettled = DesktopPetPose(date: touch.addingTimeInterval(2), touchedAt: touch, status: .working, reduceMotion: true)
        precondition(quietSettled.heartOpacity == 0)
    }
}

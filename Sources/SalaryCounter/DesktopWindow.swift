import SwiftUI
import AppKit

/// 无边框、可拖动、可置顶的桌面小窗
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    /// 恢复上次的位置；没有记录，或者那个位置已经够不着了，就用 fallback 给的默认位置。
    func restorePosition(name: String, size: NSSize, fallback: (NSRect) -> NSPoint) {
        let restored = setFrameUsingName(name)
        // 登记名字时系统也可能套用旧位置，所以要放在检查之前
        setFrameAutosaveName(name)
        setContentSize(size)
        let reachable = WindowPlacement.isReachable(frame, on: NSScreen.screens.map(\.visibleFrame))
        if !restored || !reachable, let screen = NSScreen.main {
            setFrameOrigin(fallback(screen.visibleFrame))
        }
    }

    /// 关掉并丢弃，里面的界面不再跟着计时器刷新。先让出名字，下次新建的窗口才能继续记住位置。
    func discard() {
        setFrameAutosaveName("")
        close()
        // 关闭按钮就在这个窗口里，等这次点击处理完再释放
        DispatchQueue.main.async { withExtendedLifetime(self) {} }
    }
}

@MainActor
final class DesktopWindowController {
    static let shared = DesktopWindowController()

    private var panel: FloatingPanel?
    private let autosaveName = "SalaryCounterDesktopWindow"

    func toggle() {
        if panel?.isVisible == true { hide() } else { show() }
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        applyLevel()
        panel.orderFrontRegardless()
        SettingsStore.shared.desktopShown = true
    }

    func hide() {
        panel?.discard()
        panel = nil
        SettingsStore.shared.desktopShown = false
    }

    func applyLevel() {
        guard let panel else { return }
        let onTop = SettingsStore.shared.settings.desktopAlwaysOnTop
        panel.level = onTop ? .floating : .normal
        panel.isFloatingPanel = onTop
    }

    private func makePanel() -> FloatingPanel {
        let root = DesktopView()
            .environmentObject(SettingsStore.shared)
            .environmentObject(LiveSalary.shared)
        let hosting = NSHostingView(rootView: root)
        let size = hosting.fittingSize

        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = hosting
        panel.title = "工资桌面窗口"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // 默认放在屏幕右上角
        panel.restorePosition(name: autosaveName, size: size) { visible in
            NSPoint(x: visible.maxX - size.width - 24, y: visible.maxY - size.height - 24)
        }
        return panel
    }
}

struct DesktopView: View {
    @EnvironmentObject private var store: SettingsStore
    @EnvironmentObject private var live: LiveSalary
    // 不用 @State：只装了 Command Line Tools 时，新 SDK 里的 @State 宏无法展开
    @StateObject private var hover = UIBox(false)

    var body: some View {
        let s = store.settings
        let snap = live.frame.snapshot
        let value = s.menuBarMode == .today ? snap.todayEarned : snap.monthEarned

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(snap.status.title, systemImage: snap.status.symbol)
                Spacer()
                Text(snap.hint).monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text(Fmt.money(value, symbol: s.currencySymbol, decimals: max(s.decimals, 2)))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)

            ProgressView(value: snap.progress)

            HStack {
                Text(s.menuBarMode == .today ? "今日已赚" : "本月已赚")
                Spacer()
                Text("时薪 " + Fmt.money(snap.hourly, symbol: s.currencySymbol, decimals: 2))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 270)
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if hover.value {
                Button {
                    DesktopWindowController.shared.hide()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(6)
                .help("关闭桌面窗口")
            }
        }
        .onHover { hover.value = $0 }
        .contextMenu {
            Toggle("置顶", isOn: Binding(
                get: { store.settings.desktopAlwaysOnTop },
                set: {
                    store.settings.desktopAlwaysOnTop = $0
                    DesktopWindowController.shared.applyLevel()
                }
            ))
            Picker("显示", selection: $store.settings.menuBarMode) {
                ForEach(MenuBarMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Divider()
            Button("关闭桌面窗口") { DesktopWindowController.shared.hide() }
        }
    }
}

/// 毛玻璃背景
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

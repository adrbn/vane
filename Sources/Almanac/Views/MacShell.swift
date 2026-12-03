#if os(macOS)
import AlmanacCore
import SwiftUI

/// Window shell: themed background, glass sidebar (or Ticker's icon rail), screen, inspector.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AlmanacTheme.storageKey) private var themeId = AlmanacTheme.blocks.id

    var body: some View {
        let t = AlmanacTheme.named(themeId)
        ZStack {
            ThemeBackground()
            if model.onboardingOpen {
                // Full window: the steps on the left, the real app (demo data) on the right as a live preview.
                HStack(spacing: 0) {
                    OnboardingView().frame(width: 580)
                    OnboardingPreview { shell(t) }
                }
                .transition(.opacity)
            } else {
                shell(t)
                    .blur(radius: model.settingsOpen ? 32 : 0)
                    .transition(.opacity)
            }
        }
        .overlay {
            if model.settingsOpen {
                CenteredSheet(width: 640, pinnedTop: true, onDismiss: { model.settingsOpen = false }) { MacSettingsView() }
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: Binding(get: { model.groupsOpen }, set: { model.groupsOpen = $0 })) { GroupsSheet().environment(\.theme, t) }
        .sheet(isPresented: Binding(get: { model.eventsOpen }, set: { model.eventsOpen = $0 })) { EventsSheet().environment(\.theme, t) }
        .background(WindowChrome())
        .ignoresSafeArea()
        .foregroundStyle(t.label)
        .font(t.font(13))
        .tint(t.accent)
        .environment(\.theme, t)
        .preferredColorScheme(t.scheme)
        .animation(.default, value: model.chatOpen)
        .animation(.easeOut(duration: 0.18), value: model.settingsOpen)
        .animation(.easeInOut(duration: 0.35), value: model.onboardingOpen)
        .task { openLaunchReport(); SwipeNavigation.install(model) }
        .task { await model.refreshIfStale() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await model.refreshIfStale() } }
        .onChange(of: model.chatOpen) { _, open in ChatRoom.fit(open: open) }
    }

    @Environment(\.openWindow) private var openWindow

    /// Sidebar (or rail), the current screen, and the chat panel.
    private func shell(_ t: AlmanacTheme) -> some View {
        HStack(spacing: 0) {
            if t.usesRail { IconRail() } else { ThemedSidebar() }
            VStack(spacing: 0) {
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .id("\(model.appId ?? "")-\(model.revision)")
                    .blur(radius: model.replying == nil ? 0 : 16)
                    // Outside the screen's `.id`: a sync rebuilding the screen must not close the panel or drop the draft.
                    .overlay {
                        if let r = model.replying {
                            CenteredSheet(onDismiss: { model.replying = nil }) {
                                ThemedReplySheet(review: r, version: ReviewInfo.version(r, model.store.versions(r.appId)), close: { model.replying = nil })
                            }
                        }
                    }
            }
            // A screen wider than its slot must never push the sidebar or the chat off the window.
            .frame(minWidth: 0)
            // Clipped with the screen, so the arrow slides out from behind the sidebar instead of over it.
            .overlay(alignment: model.swipeProgress < 0 ? .trailing : .leading) { SwipeArrow(progress: model.swipeProgress) }
            .clipped()
            if model.chatOpen {
                InspectorPanel()
                    .frame(width: 304)
                    .background(t.side, in: RoundedRectangle(cornerRadius: t.r - 4, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: t.r - 4, style: .continuous).strokeBorder(t.sideBorder, lineWidth: 1))
                    .padding(8)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    /// `--report week|month|year` opens that report for the current app (screenshots).
    private func openLaunchReport() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--report"), let app = model.appId, let last = model.store.lastDay(app) else { return }
        let p = i + 1 < args.count ? ReportPeriod(rawValue: args[i + 1]) ?? .week : .week
        openWindow(id: "report", value: ReportRef(appId: app, period: p, start: ReportView.start(p, last)))
    }

    @ViewBuilder private var detail: some View {
        if model.app == nil {
            Screen(title: "Vane", subtitle: "") {} content: {
                EmptyHint(title: String(localized: "No apps yet"), message: String(localized: "Add your App Store Connect key in Settings, then refresh."), symbol: "app.dashed")
            }
        } else {
            switch model.section {
            case .insights: InsightsView()
            case .listing: ListingView()
            case .reviews: ReviewsView()
            case .appStore: AppStoreView()
            case .usage: UsageScreen()
            case .sales: SalesScreen()
            case .territories: TerritoriesView()
            case .metric(let m): MetricDetailView(metric: m)
            }
        }
    }
}

extension Pane {
    var title: String {
        switch self {
        case .insights: String(localized: "Insights")
        case .listing: String(localized: "Listing")
        case .reviews: String(localized: "Reviews")
        case .appStore: String(localized: "App Store")
        case .sales: String(localized: "Sales")
        case .usage: String(localized: "Usage")
        case .territories: String(localized: "Territories")
        case .metric(let m): m.title
        }
    }

    var symbol: String {
        switch self {
        case .insights: "lightbulb.fill"
        case .listing: "doc.text.fill"
        case .reviews: "text.bubble.fill"
        case .appStore: "bag.fill"
        case .sales: "dollarsign"
        case .usage: "waveform.path.ecg"
        case .territories: "globe"
        case .metric: "chart.xyaxis.line"
        }
    }

    var themeSection: AlmanacTheme.Section {
        switch self {
        case .insights: .insights
        case .listing: .listing
        case .reviews: .reviews
        case .appStore: .appstore
        case .sales: .sales
        case .usage: .usage
        case .territories: .territories
        case .metric(let m): m == .proceeds || m == .sales ? .sales : .appstore
        }
    }

    static let group1: [Pane] = [.insights, .listing, .reviews]
    static let analytics: [Pane] = [.appStore, .sales, .usage, .territories]
}

struct ThemedSidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 44)   // traffic lights
            ThemedAppSwitcher()
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Pane.group1, id: \.self) { row($0) }
                    header(String(localized: "Analytics"))
                    ForEach(Pane.analytics, id: \.self) { row($0) }
                    header(String(localized: "Pinned charts"))
                    if model.pinned.isEmpty {
                        Text("Pin any chart to keep it here.").font(t.font(12)).foregroundStyle(t.label2).padding(.horizontal, 8)
                    }
                    ForEach(model.pinned) { m in pinRow(m) }
                }
                .padding(.top, 12)
            }
            .scrollIndicators(.never)
            if model.isDemo { demoNote }
            HStack(alignment: .center, spacing: 4) {
                ThemedSyncFooter()
                SettingsGear(size: 28)
            }
            .padding(8)
        }
        .padding([.horizontal, .bottom], 10)
        .frame(width: 224)
        .background(t.side, in: RoundedRectangle(cornerRadius: t.r - 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: t.r - 4, style: .continuous).strokeBorder(t.sideBorder, lineWidth: 1))
        .shadow(color: t.hasShadow ? Color(css: "rgba(80,60,140,0.08)") : .clear, radius: 15, y: 8)
        .padding([.leading, .vertical], 8)
    }

    private var demoNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.accent).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("Demo data").font(t.font(12, .semibold))
                Text("Three made-up apps. Your own data isn't touched.").font(t.font(11)).foregroundStyle(t.label2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(t.accentSoft, in: RoundedRectangle(cornerRadius: t.inner(10, in: t.r - 4), style: .continuous))
        .padding(.top, 8)
    }

    private func header(_ s: String) -> some View {
        Text(s).font(t.font(11, .bold)).foregroundStyle(t.label2)
            .padding(.horizontal, 8).padding(.top, 16).padding(.bottom, 6)
    }

    private func row(_ p: Pane) -> some View {
        let count = p == .reviews ? model.store.reviews(model.appId ?? "").filter { $0.needsReply && $0.rating <= 3 }.count : 0
        let dot = p == .insights && model.hasUnseenInsights
        return Button { model.section = p } label: {
            HStack(spacing: 10) {
                IconSquare(symbol: p.symbol, style: t.square(p.themeSection))
                Text(p.title).font(t.font(13, .semibold)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if count > 0 { Text("\(count)").font(t.font(12, .semibold)).foregroundStyle(t.label2).monospacedDigit() }
                if dot { UnseenDot() }
            }
            .padding(.horizontal, 6).frame(height: 34)
            .background(isOn(p) ? t.navSel : .clear, in: RoundedRectangle(cornerRadius: t.inner(10, in: t.r - 4), style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pinRow(_ m: Metric) -> some View {
        Button { model.section = .metric(m) } label: {
            HStack(spacing: 10) {
                Image(systemName: "chart.xyaxis.line").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.label2).frame(width: 16)
                Text(m.title).font(t.font(13)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 10).padding(.trailing, 6).frame(height: 30)
            .background(model.section == .metric(m) ? t.navSel : .clear, in: RoundedRectangle(cornerRadius: t.inner(10, in: t.r - 4), style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Unpin") { model.togglePin(m) } }
    }

    private func isOn(_ p: Pane) -> Bool { model.section == p }
}

struct ThemedAppSwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    var body: some View {
        Menu {
            AppMenuItems()
        } label: {
            HStack(spacing: 10) {
                if let app = model.app { AppIconView(app: app, size: 34) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.app?.name ?? String(localized: "No app")).font(t.font(14, .bold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(subtitle).font(t.font(11)).foregroundStyle(t.label2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.label2)
            }
            .padding(.horizontal, 8).padding(.vertical, 8).frame(minHeight: 52)
            .background(t.fill, in: RoundedRectangle(cornerRadius: t.inner(10, in: t.r - 4), style: .continuous))
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    }

    private var subtitle: String {
        guard let app = model.app else { return "" }
        if model.isAggregate { return String(localized: "\(model.store.appIds(app.id).count) apps") }
        return model.store.versions(app.id).last.map { String(localized: "iOS · Version \($0.version)") } ?? "iOS"
    }
}

struct ThemedSyncFooter: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @State private var showErrors = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.syncing {
                Text(model.syncStatus).foregroundStyle(t.label2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else if !model.isDemo, let d = model.updatedAt {
                // Re-drawn every 30 s so "just now" doesn't stay on screen for an hour.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text("Updated \(d.formatted(.relative(presentation: .named)))").foregroundStyle(t.label2)
                }
                Text("Refreshes automatically").foregroundStyle(t.label3).lineLimit(1)
            }
            if !model.syncErrors.isEmpty {
                Button { showErrors = true } label: {
                    Text("\(model.syncErrors.count) problems with the last refresh").foregroundStyle(t.warn).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showErrors, arrowEdge: .trailing) { SyncErrorList(errors: model.syncErrors) }
            }
        }
        .font(t.font(11))
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu { Button("Refresh Now") { Task { await model.refreshCurrent() } } }
    }
}

/// Opens Settings as a sheet inside the window.
struct SettingsGear: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    var size: CGFloat
    var body: some View {
        Button { model.settingsOpen = true } label: {
            Image(systemName: "gearshape").font(.system(size: size > 30 ? 16 : 14, weight: .semibold))
                .foregroundStyle(t.label2)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Settings (⌘,)")
    }
}

/// Ticker: 80 pt rail of icons, no labels.
/// System red, like a Dock or Mail badge without a number: "something new here".
struct UnseenDot: View {
    var body: some View {
        Circle().fill(Color(nsColor: .systemRed)).frame(width: 8, height: 8)
            .accessibilityLabel("New insights")
    }
}

struct IconRail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    var body: some View {
        VStack(spacing: 8) {
            Color.clear.frame(height: 48)   // traffic lights
            Menu {
                AppMenuItems()
            } label: {
                if let app = model.app { AppIconView(app: app, size: 32) }
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .padding(.bottom, 6)
            ForEach(Pane.group1 + Pane.analytics, id: \.self) { p in
                let on = model.section == p || (p == .appStore && { if case .metric = model.section { true } else { false } }())
                Button { model.section = p } label: {
                    Image(systemName: p.symbol).font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(on ? Color.white : Color(css: "#8E8E93"))
                        .frame(width: 40, height: 40)
                        .background(on ? t.navSel : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(alignment: .topTrailing) { if p == .insights && model.hasUnseenInsights { UnseenDot().padding(5) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(p.title)
            }
            Spacer()
            if model.isDemo {
                VStack(spacing: 3) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.accent)
                    Text("Demo").font(t.font(11, .semibold))
                }
                .frame(width: 60, height: 44)
                .background(t.accentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .help("Demo data: three made-up apps. Your own data isn't touched.")
            }
            SettingsGear(size: 40).padding(.bottom, 12)
        }
        .frame(width: 92)
        .overlay(alignment: .trailing) { t.sep.frame(width: 1) }
    }
}
#endif

#if os(macOS)
import AppKit

/// Gives the window an empty unified toolbar so the traffic lights sit 52 pt tall, inside the sidebar's rounded corner.
/// In full screen the toolbar is removed: there it would draw an opaque bar over the top of the content.
/// The chat panel takes room from the window, not from the screen: opening it widens the window
/// (as far as the display allows) so the screen keeps its width; closing it gives the width back.
@MainActor enum ChatRoom {
    static let panel: CGFloat = 320
    private static var grown: CGFloat = 0

    static func fit(open: Bool) {
        guard let w = NSApp.windows.first(where: { $0.title == "Vane" && $0.isVisible }), !w.styleMask.contains(.fullScreen), let screen = w.screen else { return }
        var f = w.frame
        let room = screen.visibleFrame
        if open {
            let add = min(panel, room.width - f.width)
            guard add > 0 else { return }
            f.size.width += add
            if f.maxX > room.maxX { f.origin.x = max(room.minX, room.maxX - f.width) }
            grown = add
        } else {
            guard grown > 0 else { return }
            f.size.width -= grown
            grown = 0
        }
        w.setFrame(f, display: true, animate: true)
    }
}

struct WindowChrome: NSViewRepresentable {
    final class Coordinator { let fullScreen = FullScreenDelegate() }

    /// Full screen keeps the toolbar on screen by default, an opaque band over the header (and removing the toolbar leaves an
    /// opaque title bar instead). Like Safari, hide it with the menu bar: it slides back on hover. SwiftUI owns the window delegate, so this sits in front of it and forwards the rest.
    final class FullScreenDelegate: NSObject, NSWindowDelegate {
        weak var inner: NSWindowDelegate?
        override func responds(to sel: Selector!) -> Bool { super.responds(to: sel) || (inner?.responds(to: sel) ?? false) }
        override func forwardingTarget(for sel: Selector!) -> Any? { inner }
        func window(_ window: NSWindow, willUseFullScreenPresentationOptions proposed: NSApplication.PresentationOptions = []) -> NSApplication.PresentationOptions {
            proposed.union([.fullScreen, .autoHideMenuBar, .autoHideDock, .autoHideToolbar])
        }
        /// The toolbar that slides down with the menu bar is an opaque white band over the header: clear it, so only
        /// the traffic lights show over the page, as in a normal window.
        func windowDidEnterFullScreen(_ n: Notification) {
            (inner as? NSWindowDelegate)?.windowDidEnterFullScreen?(n)
            DispatchQueue.main.async {
                for w in NSApp.windows where String(describing: type(of: w)).contains("FullScreen") {
                    w.isOpaque = false
                    w.backgroundColor = .clear
                    Self.clear(w.contentView?.superview ?? w.contentView)
                }
            }
        }
        private static func clear(_ v: NSView?) {
            guard let v else { return }
            let name = String(describing: type(of: v))
            if v is NSVisualEffectView || name == "NSTitlebarBackgroundView" || name == "_NSTitlebarDecorationView" { v.isHidden = true; return }
            v.subviews.forEach(clear)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window, w.toolbar == nil else { return }
            Self.install(w)
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            context.coordinator.fullScreen.inner = w.delegate
            w.delegate = context.coordinator.fullScreen
            // `--fullscreen` (screenshots): the report window with `--report`, else the main one.
            let args = CommandLine.arguments
            if args.contains("--fullscreen"), w.title == (args.contains("--report") ? "Report" : "Vane") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { NSApp.activate(); w.toggleFullScreen(nil) }
            }
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private static func install(_ w: NSWindow) {
        let tb = NSToolbar(identifier: "almanac.main")
        tb.showsBaselineSeparator = false
        w.toolbar = tb
        w.toolbarStyle = .unified
    }
}
#endif

#if os(macOS)
/// Back/forward swipe feedback, as in browsers: an arrow bubble slides in from the edge and fills once the swipe will go through.
private struct SwipeArrow: View {
    @Environment(\.theme) private var t
    var progress: CGFloat
    var body: some View {
        let p = min(abs(progress), 1)
        let ready = p > 0.33          // ~where the system commits the swipe
        Image(systemName: progress < 0 ? "chevron.right" : "chevron.left")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(ready ? t.onAccent : t.label)
            .frame(width: 44, height: 44)
            .background(ready ? t.accent : t.card, in: Circle())
            .overlay(Circle().strokeBorder(t.sep2, lineWidth: ready ? 0 : 1))
            .scaleEffect(0.7 + 0.3 * min(p * 3, 1))
            .offset(x: (progress < 0 ? 1 : -1) * (56 - 76 * min(p * 3, 1)))
            .opacity(p == 0 ? 0 : 1)
            .animation(.snappy(duration: 0.15), value: ready)
            .allowsHitTesting(false)
    }
}

/// What went wrong in the last refresh, one step per line, selectable so it can be copied into a bug report.
private struct SyncErrorList: View {
    @Environment(AppModel.self) private var model
    var errors: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Problems with the last refresh").font(.headline)
            ForEach(errors, id: \.self) { Text($0).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            Button("Refresh Now") { Task { await model.refreshCurrent() } }.disabled(model.syncing)
        }
        .padding(16).frame(width: 360, alignment: .leading)
    }
}
#endif

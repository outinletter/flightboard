import SwiftUI
import Combine


extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum Theme {
    /// Classic departure-board theme (black and yellow) for the whole app. Kept in sync by BoardStore.boardStyle.
    static var isClassic = UserDefaults.standard.string(forKey: "board.style") != "standard"   // classic unless the user chose 기본
    private static func pick(_ standard: UInt32, _ classic: UInt32) -> Color { Color(hex: isClassic ? classic : standard) }

    // Page and chrome
    static var bg: Color { pick(0x0F1C36, 0x121212) }   // standard: option A darker page
    static var navy: Color { bg }
    static let tile = Color(hex: 0x294676)
    static let panel = Color(hex: 0x3158B8)
    static let line = Color(hex: 0x5476C4)
    static var mint: Color { pick(0x91D9E8, 0xFFD23F) }
    static let mintSoft = Color(hex: 0x416BC4)
    static var text: Color { pick(0xF4F7FF, 0xF2F2F2) }
    static var muted: Color { pick(0xC1D1F2, 0xB3B3B3) }
    static let orange = Color(hex: 0xFFD49A)
    static let orangeSoft = Color(hex: 0x624C36)
    static let selectedBlue = mintSoft
    static let schedulePanel = Color(hex: 0x29313C)
    static let scheduleText = Color(hex: 0xB5BBC4)
    // Board
    static var board: Color { pick(0x21355B, 0x1A1A1A) }
    static var boardRow: Color { pick(0x21355B, 0x1A1A1A) }
    static var boardHeader: Color { pick(0x18294A, 0x1A1A1A) }
    static var boardRowAlt: Color { pick(0x263E68, 0x1A1A1A) }   // alternate rows (classic: none)
    static var boardTile: Color { pick(0x101C36, 0x2C2C2C) }   // darker/lighter than the row so characters stand out
    static var boardLine: Color { pick(0x2F4870, 0x2A2A2A) }
    static var boardNext: Color { pick(0x2E5276, 0x2B2712) }   // highlight for the next flight
    static var amber: Color { pick(0xF2D2AE, 0xFFD23F) }       // accent: pastel peach / board yellow
    static var boardMuted: Color { pick(0xC9D4EA, 0x9A9A9A) }
    static var boardInk: Color { bg }
    // Sheets and cards (flight detail, pickers, info)
    static var card: Color { pick(0x21355B, 0x1E1E1E) }
    static var cardLine: Color { pick(0x3A5585, 0x363636) }
    static var peach: Color { pick(0xF2D2AE, 0xFFD23F) }
    static var pastelMint: Color { pick(0xB4E0E8, 0xFFD23F) }
    static var label: Color { pick(0xA9BBDA, 0xA6A6A6) }
    static var value: Color { pick(0xF2F5FB, 0xF2F2F2) }
    static var field: Color { pick(0x1A2B4C, 0x1E1E1E) }   // search box and segmented control

    /// UIKit appearance that SwiftUI's segmented picker uses; call after switching themes.
    static func applyAppearance() {
        let seg = UISegmentedControl.appearance()
        // Classic: yellow selected segment with dark text so the choice is obvious on black.
        seg.backgroundColor = UIColor(isClassic ? Color(hex: 0x2A2A2A) : field)
        seg.selectedSegmentTintColor = UIColor(isClassic ? Color(hex: 0xFFD23F) : cardLine)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(isClassic ? Color(hex: 0xB3B3B3) : label)], for: .normal)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(isClassic ? Color(hex: 0x121212) : value),
                                    .font: UIFont.systemFont(ofSize: 14, weight: .semibold)], for: .selected)
    }
}

/// Board colors: standard (pastel navy) or classic (black and yellow departure board).
struct BoardPalette {
    let board, header, row, rowAlt, next, line, tile, text, dest, muted, accent, eyebrow: Color
    static var standard: BoardPalette { BoardPalette(board: Theme.board, header: Theme.boardHeader, row: Theme.boardRow, rowAlt: Theme.boardRowAlt,
                                       next: Theme.boardNext, line: Theme.boardLine, tile: Theme.boardTile, text: Theme.value,
                                       dest: Theme.value, muted: Theme.boardMuted, accent: Theme.amber, eyebrow: Theme.pastelMint) }
    static let classic = BoardPalette(board: Color(hex: 0x1A1A1A), header: Color(hex: 0x1A1A1A), row: Color(hex: 0x1A1A1A), rowAlt: Color(hex: 0x1A1A1A),
                                      next: Color(hex: 0x2B2712), line: Color(hex: 0x2A2A2A), tile: Color(hex: 0x2C2C2C), text: Color(hex: 0xF2F2F2),
                                      dest: Color(hex: 0xFFD23F), muted: Color(hex: 0x9A9A9A), accent: Color(hex: 0xFFD23F), eyebrow: Color(hex: 0xFFD23F))
}

extension View {
    func eyebrow() -> some View {
        font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(Theme.pastelMint)
    }
    func titleStyle(_ size: CGFloat = 26) -> some View {
        font(.system(size: size, weight: .bold)).tracking(-size * 0.04).foregroundStyle(Theme.text)
    }
    func card() -> some View {
        background(Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
    }
}

private struct FlipGlyph: View {
    let value: String
    var size: CGFloat = 28
    var delay: Double = 0
    var cycle: Int = 0
    var color: Color = .white
    var tile: Color = Theme.boardTile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String
    @State private var incoming: String
    @State private var topAngle = 0.0
    @State private var bottomAngle = 90.0
    @State private var flipping = false   // the 4 layered halves exist only during a flip

    init(_ value: String, size: CGFloat = 28, delay: Double = 0, cycle: Int = 0, color: Color = .white, tile: Color = Theme.boardTile) {
        self.value = value; self.size = size; self.delay = delay; self.cycle = cycle; self.color = color; self.tile = tile
        _shown = State(initialValue: value)
        _incoming = State(initialValue: value)
    }
    private var blank: Bool { value == " " && shown == " " }
    private var w: CGFloat { size * 0.8 }
    private var h: CGFloat { size * 1.5 }   // taller tiles; glyphs are stretched vertically below
    var body: some View {
        ZStack {
            if flipping {
                half(incoming, top: true)
                half(shown, top: false)
                half(shown, top: true, angle: topAngle)
                half(incoming, top: false, angle: bottomAngle)
            } else if shown == " " {
                tile.opacity(0.25)                                   // blank tile: a plain box
            } else {
                Text(shown).font(.system(size: size, weight: .bold, design: .monospaced))
                    .scaleEffect(x: 1, y: 1.12).foregroundStyle(color)
                    .frame(width: w, height: h).background(tile)
            }
            Rectangle().fill(.black.opacity(blank ? 0.1 : 0.45)).frame(width: w, height: 1)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .task(id: "\(value)|\(cycle)") { await flip() }
        .accessibilityHidden(true)
    }
    private func half(_ digit: String, top: Bool, angle: Double = 0) -> some View {
        Text(digit).font(.system(size: size, weight: .bold, design: .monospaced))
            .scaleEffect(x: 1, y: 1.12)
            .foregroundStyle(color).frame(width: w, height: h)
            .frame(height: h / 2, alignment: top ? .top : .bottom).clipped()
            .background(tile.opacity(digit == " " ? 0.25 : 1))
            .rotation3DEffect(.degrees(angle), axis: (1, 0, 0),
                              anchor: top ? .bottom : .top, perspective: 0.5)
            .frame(width: w, height: h, alignment: top ? .top : .bottom)
    }
    @MainActor private func flip() async {
        var transaction = Transaction(); transaction.disablesAnimations = true
        withTransaction(transaction) {
            shown = incoming; topAngle = 0; bottomAngle = 90
        }
        guard shown != value || cycle > 0 else { return }
        if reduceMotion {
            withTransaction(transaction) { shown = value; incoming = value }
            return
        }
        do {
            try await Task.sleep(for: .seconds(delay))
            try Task.checkCancellation()
            withTransaction(transaction) { flipping = true }
            incoming = value
            withAnimation(.easeIn(duration: 0.28)) { topAngle = -90 }
            try await Task.sleep(for: .milliseconds(280))
            withAnimation(.easeOut(duration: 0.28)) { bottomAngle = 0 }
            try await Task.sleep(for: .milliseconds(280))
            withTransaction(transaction) { shown = value; topAngle = 0; bottomAngle = 90; flipping = false }
        } catch {
            // A new value or disappearing view cancels the previous flip; settle on the latest value.
            withTransaction(transaction) { shown = value; incoming = value; topAngle = 0; bottomAngle = 90; flipping = false }
        }
    }
}

private struct FlipText: View {
    let text: String
    var size: CGFloat = 18
    var periodic = false
    var trigger = 0
    var color: Color = .white
    var startDelay: Double = 0   // offsets this field so a whole row flips left to right
    var tile: Color = Theme.boardTile
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var cycle = 0
    private var shouldRepeat: Bool { periodic && !reduceMotion && scenePhase == .active }
    var body: some View {
        let chars = Array(text)
        HStack(spacing: 2) {
            ForEach(chars.indices, id: \.self) { i in
                FlipGlyph(String(chars[i]), size: size, delay: startDelay + Double(i) * 0.07, cycle: chars[i] == " " ? 0 : cycle + trigger, color: color, tile: tile)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(text)
            .task(id: shouldRepeat) {
                guard shouldRepeat else { return }
                do {
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(5))
                        try Task.checkCancellation()
                        cycle &+= 1
                    }
                } catch { }
            }
    }
}

/// Runs a gentle left-to-right re-flip of visible rows, like a board settling.
/// It only signals the row being flipped (not observed by the board), so the board itself is not redrawn.
@MainActor private final class BoardFlipSequence {
    let pulses = PassthroughSubject<Int, Never>()
    private var visible = Set<Int>()
    func appear(_ slot: Int) { visible.insert(slot) }
    func disappear(_ slot: Int) { visible.remove(slot) }
    func run(slots: Int) async {
        do {
            try await Task.sleep(for: .seconds(6))
            while !Task.isCancelled {
                for slot in 0..<slots where visible.contains(slot) {
                    try Task.checkCancellation()
                    pulses.send(slot)
                    try await Task.sleep(for: .seconds(0.45))
                }
                try await Task.sleep(for: .seconds(8))
            }
        } catch { }
    }
}

enum BoardText {
    /// Fixed-width tile text: uppercase, padded or cut to `width` characters so every row lines up.
    static func slot(_ text: String, width: Int) -> String {
        let upper = text.uppercased()
        return upper.count >= width ? String(upper.prefix(width)) : upper + String(repeating: " ", count: width - upper.count)
    }
    /// "2026-12-17" -> "12/17".
    static func shortDate(_ date: String) -> String {
        let p = date.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])/\(p[2])" : date
    }
    static func dateLabel(_ date: String, offset: Int) -> String {
        guard let midnight = Timetable.utcMidnight(date) else { return date }
        let f = DateFormatter(); f.locale = Locale(identifier: "ko_KR"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "M월 d일 (E)"
        let day = f.string(from: midnight)
        return offset == 0 ? "\(day) · 오늘" : offset == 1 ? "\(day) · 내일" : day
    }
}

struct RadarView: View {
    @EnvironmentObject private var store: BoardStore
    @State private var flips = BoardFlipSequence()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var pickingAirport = false
    @State private var showingInfo = false
    @FocusState private var searchFocused: Bool
    @State private var showPassed = false
    @State private var pickingRegion = false
    @State private var selected: FlightRef?
    @State private var boardWidth: CGFloat = 360
    // Tile metrics: glyph width = size * 0.8, 2pt spacing.
    @ScaledMetric(relativeTo: .body) private var scaledText: CGFloat = 16
    private var textSize: CGFloat { min(scaledText, 19) }
    private var timeSize: CGFloat { textSize }   // time tiles match the flight-number tiles
    private var classic: Bool { store.boardStyle == .classic }
    private var pal: BoardPalette { classic ? .classic : .standard }
    /// Classic rows are one line with a remark column, so tiles are a little smaller.
    private var flapSize: CGFloat { classic ? textSize * 0.875 : textSize }
    private let classicRemarkWidth: CGFloat = 40
    private var destinationWidth: Int {
        let cell = flapSize * 0.8 + 2
        let used = 20 + cell * 5 + cell * 6 + (classic ? 24 + classicRemarkWidth : 16)
        return max(6, min(boardWidth > 480 ? 20 : 14, Int((boardWidth - used) / cell)))   // wider board in landscape
    }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                // Landscape: controls in a left column, the board takes the rest of the width and full height.
                HStack(alignment: .top, spacing: 12) {
                    ScrollView { VStack(spacing: 10) { controls }.padding(.bottom, 8) }
                        .frame(width: 300)
                        .scrollDismissesKeyboard(.interactively)
                    board.frame(maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 10) {
                    controls
                    board.frame(maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 10).padding(.top, 6)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .tint(Theme.mint)
        .sensoryFeedback(.selection, trigger: store.direction)
        .sensoryFeedback(.selection, trigger: store.dayOffset)
        .sensoryFeedback(.selection, trigger: store.airport)
        .sensoryFeedback(.selection, trigger: store.regionID)
        .sensoryFeedback(.selection, trigger: store.airlineID)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task {
            while !Task.isCancelled { store.tick(); try? await Task.sleep(for: .seconds(30)) }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { store.tick() } }
        #if DEBUG
        .onAppear(perform: applyScreenshotScene)
        #endif
        .sheet(isPresented: $pickingAirport) { AirportPicker().environmentObject(store).tint(Theme.mint) }
        .sheet(isPresented: $showingInfo) { InfoView().environmentObject(store).tint(Theme.mint) }
        .sheet(item: $selected) { ref in FlightDetailView(flightNumber: ref.id).environmentObject(store).tint(Theme.mint) }
        .sheet(isPresented: $pickingRegion) { FilterPicker().environmentObject(store).tint(Theme.mint) }
        .onChange(of: "\(store.airport)|\(store.direction.rawValue)|\(store.date)") { _, _ in showPassed = false }
    }

    @ViewBuilder private func flightMenu(_ number: String) -> some View {
        Button { selected = FlightRef(id: number) } label: { Label("상세 보기", systemImage: "info.circle") }
        Button { UIPasteboard.general.string = number } label: { Label("편명 복사", systemImage: "doc.on.doc") }
        let airline = String(number.prefix(2))
        Button { store.airlineID = airline } label: { Label("이 항공사만 보기 · \(store.timetable.airlineName(airline))", systemImage: "line.3.horizontal.decrease.circle") }
    }

    @ViewBuilder private var controls: some View {
        header
        Picker("방향", selection: $store.direction) {
            ForEach(Timetable.Direction.allCases) { Text("\($0.korean) · \($0.title)").tag($0) }
        }.pickerStyle(.segmented).id(store.boardStyle)   // recreate so the new UIKit appearance applies
        dateBar
        searchField
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("FLIGHT BOARD").eyebrow()
                Button { pickingAirport = true } label: {
                    HStack(spacing: 6) {
                        Text(store.airport).font(.system(size: 24, weight: .bold, design: .monospaced))
                        Text(store.timetable.koreanCity(store.airport)).font(.system(size: 17, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.mint)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("공항 \(store.timetable.koreanCity(store.airport)), 변경")
            }
            Spacer()
            Button { showingInfo = true } label: { Image(systemName: "info.circle").font(.title3).frame(width: 44, height: 44) }
                .accessibilityLabel("자료 출처와 안내")
        }
    }

    private var dateBar: some View {
        HStack {
            Button { store.step(-1) } label: { Image(systemName: "chevron.left").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .disabled(!store.canGoBack).accessibilityLabel("이전 날짜")
            Spacer()
            Button { store.dayOffset = 0 } label: {
                VStack(spacing: 1) {
                    Text(BoardText.dateLabel(store.date, offset: store.dayOffset)).font(.headline).foregroundStyle(Theme.text)
                    Text(store.dayOffset > 0 ? "눌러서 오늘로" : "오프라인 시간표 · 실시간 아님 · 현지 시각").font(.caption)
                        .foregroundStyle(store.dayOffset > 0 ? Theme.mint : Theme.label)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(store.dayOffset == 0)
            .accessibilityLabel(BoardText.dateLabel(store.date, offset: store.dayOffset))
            .accessibilityHint(store.dayOffset > 0 ? "오늘 날짜로 돌아갑니다" : "")
            Spacer()
            Button { store.step(1) } label: { Image(systemName: "chevron.right").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .disabled(!store.canGoForward).accessibilityLabel("다음 날짜")
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted).accessibilityHidden(true)
                TextField("", text: $store.search, prompt: Text("편명 조회(KE703) · 도시·항공사").foregroundStyle(Theme.muted.opacity(0.7)))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.search)
                    .focused($searchFocused).onSubmit { searchFocused = false }
                    .accessibilityLabel("편명 조회 또는 도시, 항공사 검색")
                if !store.search.isEmpty {
                    Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("검색어 지우기")
                }
            }.font(.body).padding(.leading, 12).padding(.trailing, store.search.isEmpty ? 12 : 0).frame(minHeight: 44)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardLine.opacity(0.6)))
            regionButton
            if searchFocused {
                Button("취소") { store.search = ""; searchFocused = false }
                    .font(.body).foregroundStyle(Theme.mint)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: searchFocused)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button { searchFocused = false } label: { Image(systemName: "keyboard.chevron.compact.down") }
                    .accessibilityLabel("키보드 닫기")
            }
        }
    }

    #if DEBUG
    /// Debug-only launch options for App Store screenshots, e.g. `-shotAirport ICN -shotDay 1 -shotScene detail -shotFlight KE907`.
    private func applyScreenshotScene() {
        let args = ProcessInfo.processInfo.arguments
        func value(_ key: String) -> String? { args.firstIndex(of: key).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
        if let code = value("-shotAirport") { store.airport = code }
        if let day = value("-shotDay").flatMap(Int.init) { store.dayOffset = day }
        if let region = value("-shotRegion") { store.regionID = region }
        if let query = value("-shotSearch") { store.search = query }
        switch value("-shotScene") {
        case "detail": selected = FlightRef(id: value("-shotFlight") ?? "KE907")
        case "region": pickingRegion = true
        case "info": showingInfo = true
        case "airport": pickingAirport = true
        default: break
        }
    }
    #endif

    private var regionButton: some View {
        let region = store.timetable.region(store.regionID)
        let active = region != nil || store.airlineID != nil
        let label = [region.map { String($0.name.split(separator: "/").first ?? "") }, store.airlineID.map { store.timetable.airlineName($0) }]
            .compactMap { $0 }.joined(separator: " · ")
        return Button { searchFocused = false; pickingRegion = true } label: {
            HStack(spacing: 4) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                Text(active ? label : "필터").lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .frame(maxWidth: 150)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(active ? Theme.boardInk : Theme.value)
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(active ? Theme.pastelMint : Theme.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(active ? .clear : Theme.cardLine.opacity(0.6)))
        }
        .buttonStyle(PressableStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(active ? "필터 \(label), 변경" : "필터: 지역과 항공사 선택")
    }

    @ViewBuilder private var board: some View {
        if store.flightQuery != nil { flightResults } else { departureBoard }
    }

    private var departureBoard: some View {
        let rows = store.rows
        let passedCount = store.dayOffset == 0 ? (rows.firstIndex { !store.hasPassed($0) } ?? rows.count) : 0
        let shown = showPassed ? rows : Array(rows.dropFirst(passedCount))
        let nextSlot = store.nextIndex == nil ? nil : (showPassed ? passedCount : 0)
        let animate = !reduceMotion && scenePhase == .active && !pickingAirport && !showingInfo && selected == nil
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                let cell = flapSize * 0.8 + 2
                Text("TIME").frame(width: cell * 5, alignment: .leading)
                if classic {
                    Text(store.direction == .departures ? "DESTINATION" : "ORIGIN").frame(width: cell * CGFloat(destinationWidth), alignment: .leading)
                    Text("FLIGHT").frame(width: cell * 6, alignment: .leading)
                    Spacer(minLength: 0)
                    Text("REMARK").frame(width: classicRemarkWidth, alignment: .trailing)
                } else {
                    Text("FLIGHT").frame(width: cell * 6, alignment: .leading)
                    Text(store.direction == .departures ? "DESTINATION" : "ORIGIN")
                    Spacer(minLength: 0)
                }
            }.font(.system(size: 10, weight: .bold)).tracking(classic ? 1 : 2).lineLimit(1).foregroundStyle(pal.eyebrow)
            .padding(.horizontal, 10).padding(.vertical, 8).background(pal.header)
            Rectangle().fill(pal.line).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if passedCount > 0 {
                            Button { withAnimation(.easeInOut(duration: 0.2)) { showPassed.toggle() } } label: {
                                HStack {
                                    Text(showPassed ? "지난 편 \(passedCount)개 숨기기" : "지난 편 \(passedCount)개 보기")
                                    Image(systemName: showPassed ? "chevron.up" : "chevron.down")
                                    Spacer()
                                }.font(.subheadline.weight(.semibold)).foregroundStyle(pal.muted)
                                    .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).id(-1)
                            Rectangle().fill(pal.line).frame(height: 1)
                        }
                        ForEach(Array(shown.enumerated()), id: \.offset) { slot, row in
                            Button { selected = FlightRef(id: row.flightNumber) } label: {
                                BoardRow(row: row, timetable: store.timetable, direction: store.direction,
                                         passed: store.hasPassed(row), next: slot == nextSlot, alternate: slot % 2 == 1,
                                         timeSize: flapSize, textSize: flapSize, classic: classic, palette: pal, remarkWidth: classicRemarkWidth,
                                         destinationWidth: destinationWidth, slot: slot, pulses: flips.pulses)
                            }.buttonStyle(PressableStyle())
                                .contextMenu { flightMenu(row.flightNumber) }
                                .accessibilityHint("편 상세 정보 보기")
                                .id(slot)
                                .onAppear { flips.appear(slot) }.onDisappear { flips.disappear(slot) }
                            Rectangle().fill(pal.line).frame(height: 1)
                        }
                        if !shown.isEmpty && store.dayOffset == 0 && store.canGoForward {
                            Button { store.step(1) } label: {
                                HStack(spacing: 6) {
                                    Text("내일 시간표 보기")
                                    Image(systemName: "arrow.right")
                                }.font(.subheadline.weight(.semibold)).foregroundStyle(pal.eyebrow)
                                    .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if shown.isEmpty && passedCount > 0 {
                            VStack(spacing: 10) {
                                Text("오늘 남은 \(store.direction.korean)편이 없습니다").font(.headline)
                                if store.canGoForward {
                                    Button("내일 시간표 보기") { store.step(1) }
                                        .font(.subheadline.weight(.semibold)).buttonStyle(.borderedProminent).tint(Theme.amber).foregroundStyle(Theme.boardInk)
                                }
                            }.padding(24)
                        }
                        if rows.isEmpty {
                            VStack(spacing: 6) {
                                Text(store.search.isEmpty ? "이 날짜에 공개된 운항편이 없습니다" : "검색 결과가 없습니다").font(.headline)
                                Text(store.search.isEmpty ? "다른 날짜나 공항을 선택해 보세요. 수집된 시간표 범위 밖일 수 있습니다." : "도시나 항공사 이름, 또는 편명(KE703)으로 찾아보세요.")
                                    .font(.subheadline).foregroundStyle(pal.muted).multilineTextAlignment(.center)
                            }.padding(24)
                        }
                    }
                }.scrollDismissesKeyboard(.interactively)
                    .onAppear { proxy.scrollTo(showPassed ? max(0, passedCount - 1) : -1, anchor: .top) }
                    .onChange(of: showPassed) { _, expanded in if expanded { proxy.scrollTo(max(0, passedCount - 1), anchor: .top) } }
            }
            Rectangle().fill(pal.line).frame(height: 1)
            Text("\(rows.count)편 · \(store.timetable.sources.map { "\(store.timetable.airlineName($0.airline)) \($0.collectedAt.suffix(5))" }.joined(separator: " · ")) 수집")
                .font(.caption).foregroundStyle(pal.muted).frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .background(pal.board)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(pal.line))
        .background(GeometryReader { g in Color.clear.onAppear { boardWidth = g.size.width }.onChange(of: g.size.width) { _, w in boardWidth = w } })
        .task(id: "\(animate)|\(shown.count)") { if animate { await flips.run(slots: shown.count) } }
    }

    private var flightResults: some View {
        let numbers = store.flightResults
        return VStack(spacing: 0) {
            HStack { Text("편명 조회 · 전체 시간표").eyebrow(); Spacer(); Text("\(numbers.count)편").font(.system(size: 12)).foregroundStyle(Theme.boardMuted) }
                .padding(.horizontal, 12).padding(.vertical, 9)
            Rectangle().fill(Theme.boardLine).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(numbers, id: \.self) { number in
                        Button { selected = FlightRef(id: number) } label: { FlightResultRow(flightNumber: number, timetable: store.timetable) }
                            .buttonStyle(PressableStyle())
                            .contextMenu { flightMenu(number) }
                        Rectangle().fill(Theme.boardLine).frame(height: 1)
                    }
                    if numbers.isEmpty {
                        VStack(spacing: 6) {
                            Text("일치하는 편명이 없습니다").font(.headline)
                            Text("KE703, 7C101처럼 항공사 코드와 번호로 찾아보세요. 수집된 시간표에 있는 편만 나옵니다.")
                                .font(.subheadline).foregroundStyle(Theme.boardMuted).multilineTextAlignment(.center)
                        }.padding(24)
                    }
                }
            }.scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.board)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.boardLine))
    }
}

struct FlightRef: Identifiable, Hashable { let id: String }

/// Standard pressed feedback for tappable rows and cards.
private struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(Color.white.opacity(configuration.isPressed ? 0.12 : 0))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct BoardRow: View {
    let row: Timetable.Row
    let timetable: Timetable
    let direction: Timetable.Direction
    let passed: Bool
    let next: Bool
    var alternate = false
    let timeSize: CGFloat
    let textSize: CGFloat
    var classic = false
    var palette: BoardPalette = .standard
    var remarkWidth: CGFloat = 40
    let destinationWidth: Int
    let slot: Int
    let pulses: PassthroughSubject<Int, Never>
    @State private var pulse = 0

    var body: some View {
        Group { if classic { classicBody } else { standardBody } }
            .onReceive(pulses.filter { [slot] in $0 == slot }) { _ in pulse &+= 1 }
    }

    /// Classic departure board: one line — time, destination (yellow), flight, remark.
    private var classicBody: some View {
        let dim = palette.muted
        return HStack(spacing: 8) {
            FlipText(text: row.time, size: timeSize, trigger: pulse, color: passed ? dim : palette.text, tile: palette.tile)
            FlipText(text: BoardText.slot(timetable.city(row.otherAirport), width: destinationWidth), size: textSize, trigger: pulse,
                     color: passed ? dim : palette.dest, startDelay: 5 * 0.07, tile: palette.tile)
            FlipText(text: BoardText.slot(row.flightNumber, width: 6), size: textSize, trigger: pulse,
                     color: passed ? dim : palette.text, startDelay: Double(5 + destinationWidth) * 0.07, tile: palette.tile)
            Spacer(minLength: 0)
            Text(classicRemark).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(next ? palette.accent : passed ? dim : palette.text)
                .frame(width: remarkWidth, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(next ? palette.next : palette.row)
        .overlay(alignment: .leading) { if next { Rectangle().fill(palette.accent).frame(width: 3) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
    private var classicRemark: String {
        if passed { return direction == .departures ? "출발" : "도착" }
        return next ? "다음" : "예정"
    }

    private var standardBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                FlipText(text: row.time, size: timeSize, trigger: pulse, color: passed ? Theme.label.opacity(0.75) : Theme.value)
                FlipText(text: BoardText.slot(row.flightNumber, width: 6), size: textSize, trigger: pulse, color: passed ? Theme.label.opacity(0.75) : Theme.value, startDelay: 5 * 0.07)
                FlipText(text: BoardText.slot(timetable.city(row.otherAirport), width: destinationWidth), size: textSize, trigger: pulse, color: passed ? Theme.label.opacity(0.75) : Theme.value, startDelay: 11 * 0.07)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Text(timetable.airlineName(row.airline)).foregroundStyle(Theme.value.opacity(passed ? 0.7 : 1)).layoutPriority(2)
                Text("· \(timetable.koreanCity(row.otherAirport))").layoutPriority(2)
                if let minutes = row.duration { Text("· \(Timetable.durationText(minutes))").layoutPriority(1) }
                if row.dayShift > 0 { Text("· +1일").foregroundStyle(Theme.amber).layoutPriority(2) }
                if let aircraft = Timetable.aircraftShort(row.aircraft) { Text("· \(aircraft)") }
                Spacer(minLength: 4)
                StatusPill(text: remark, style: passed ? .passed : next ? .next : .scheduled).layoutPriority(3)
            }.font(.subheadline).foregroundStyle(Theme.boardMuted).lineLimit(1)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(next ? Theme.boardNext : alternate ? Theme.boardRowAlt : Theme.boardRow)
        .overlay(alignment: .leading) { if next { Rectangle().fill(Theme.amber).frame(width: 3) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
    private var remark: String {
        if passed { return direction == .departures ? "출발함" : "도착함" }
        return next ? "다음 편" : "예정"
    }
    private var spoken: String {
        let place = timetable.koreanCity(row.otherAirport) + (direction == .departures ? "행" : "발")
        return "\(row.time), \(timetable.airlineName(row.airline)) \(row.flightNumber), \(place), \(passed ? (direction == .departures ? "출발 시각 지남" : "도착 시각 지남") : remark)"
    }
}

private struct StatusPill: View {
    enum Style { case next, scheduled, passed }
    let text: String
    let style: Style
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .foregroundStyle(style == .next ? Theme.boardInk : style == .scheduled ? Theme.value : Theme.label)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(style == .next ? Theme.amber : .clear))
            .overlay(Capsule().stroke(style == .scheduled ? Theme.label.opacity(0.6) : .clear))
    }
}

private struct FlightResultRow: View {
    let flightNumber: String
    let timetable: Timetable
    var body: some View {
        let entries = timetable.entries(of: flightNumber)
        let routes = Array(Set(entries.map { "\($0.o)→\($0.d)" })).sorted()
        let first = entries.first
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(flightNumber).font(.system(size: 20, weight: .bold, design: .monospaced)).foregroundStyle(Theme.amber)
                Text(timetable.airlineName(flightNumber.prefix(2).description)).font(.system(size: 13)).foregroundStyle(Theme.boardMuted)
            }.frame(width: 108, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                if let f = first {
                    Text("\(timetable.koreanCity(f.o)) \(f.dep ?? "--:--") → \(timetable.koreanCity(f.d)) \(f.arr ?? "--:--")\(f.arrDay > 0 ? " +\(f.arrDay)" : "")")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                }
                Text(routes.joined(separator: " · ") + (entries.count > 1 ? " · 시간표 \(entries.count)개" : ""))
                    .font(.system(size: 13, design: .monospaced)).foregroundStyle(Theme.boardMuted)
            }.lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Theme.boardMuted)
        }
        .padding(.horizontal, 12).padding(.vertical, 11).background(Theme.boardRow).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct FlightDetailView: View {
    let flightNumber: String
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    @State private var history: [String] = []   // flights opened from "돌아오는 편" / "같은 노선"
    @State private var showOtherPeriods = false
    private var current: String { history.last ?? flightNumber }
    var body: some View {
        let t = store.timetable
        let flightNumber = current
        let all = t.entries(of: flightNumber)
        let entries = all.filter { !ended($0) } + all.filter { ended($0) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(flightNumber).font(.system(size: 32, weight: .bold, design: .monospaced)).foregroundStyle(Theme.peach)
                        Text(t.airlineName(String(flightNumber.prefix(2)))).font(.headline).foregroundStyle(Theme.label)
                    }
                    if let primary = entries.first { segment(primary, t) }
                    gapNotice(all)
                    let others = Array(entries.dropFirst())
                    if !others.isEmpty {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { showOtherPeriods.toggle() } } label: {
                            HStack(spacing: 6) {
                                Text(showOtherPeriods ? "다른 기간 시간표 숨기기" : "다른 기간 시간표 \(others.count)개 보기")
                                Image(systemName: showOtherPeriods ? "chevron.up" : "chevron.down")
                                Spacer()
                            }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.pastelMint)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if showOtherPeriods { ForEach(others, id: \.self) { e in segment(e, t) } }
                    }
                    related(t, flightNumber)
                    Text("공개 운항 시간표 기준이며 실시간 정보가 아닙니다. 지연·결항·게이트는 항공사·공항 안내를 확인하세요. 시각은 각 공항의 현지 시각입니다.")
                        .font(.footnote).foregroundStyle(Theme.label)
                }.padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .foregroundStyle(.white)
            .navigationTitle("편 상세").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { history.removeLast(); showOtherPeriods = false } label: { Label(history.count > 1 ? history[history.count - 2] : self.flightNumber, systemImage: "chevron.left") }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func related(_ t: Timetable, _ number: String) -> some View {
        let returns = t.returnFlights(of: number)
        let firstOrigin = t.entries(of: number).first?.homeAirport ?? "ICN"
        let others = Array(t.sameRouteFlights(of: number, on: store.todayAt(firstOrigin)).prefix(12))
        if !returns.isEmpty { chips("돌아오는 편", returns.map { ($0, t.entries(of: $0).first.map { $0.dep.map { "\($0) 출발" } ?? $0.arr.map { "\($0) 도착" } ?? "" } ?? "") }) }
        if !others.isEmpty { chips("같은 노선의 다른 편", others.map { ($0.flightNumber, "\($0.knownTime) · \(t.airlineName($0.a))") }) }
    }
    private func chips(_ title: String, _ items: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.label)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(items, id: \.0) { number, caption in
                    Button { history.append(number); showOtherPeriods = false } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(number).font(.system(size: 17, weight: .bold, design: .monospaced)).foregroundStyle(Theme.peach)
                            Text(caption).font(.footnote).foregroundStyle(Theme.label).lineLimit(1)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 9)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardLine.opacity(0.6)))
                    }.buttonStyle(PressableStyle()).accessibilityLabel("\(number), \(caption), 상세 보기")
                }
            }
        }
    }

    private func ended(_ e: Timetable.Entry) -> Bool { e.to < store.todayAt(e.homeAirport) }
    /// Next departure date, skipping today when today's departure time has already passed.
    private func upcoming(_ e: Timetable.Entry) -> String? {
        let today = store.todayAt(e.homeAirport)
        guard let day = Timetable.nextDeparture(e, onOrAfter: today) else { return nil }
        let p = e.knownTime.split(separator: ":").compactMap { Int($0) }
        let offset = e.depOff ?? e.arrOff ?? 540
        if day == today, p.count == 2, let midnight = Timetable.utcMidnight(today),
           midnight.addingTimeInterval(TimeInterval((p[0] * 60 + p[1] - offset) * 60)) < store.now,
           let tomorrow = Timetable.shift(today, by: 1) {
            return Timetable.nextDeparture(e, onOrAfter: tomorrow)
        }
        return day
    }
    private func periodLabel(_ e: Timetable.Entry) -> some View {
        let status = Timetable.status(e, today: store.todayAt(e.homeAirport))
        let text = status == .current ? "현재 시간표" : status == .upcoming ? "이후 시간표" : "종료된 시간표"
        return HStack(spacing: 6) {
            Text(text).foregroundStyle(status == .current ? Theme.peach : Theme.label)
            Text("· \(Timetable.seasonLabel(e))").foregroundStyle(Theme.label)
        }.font(.caption.weight(.semibold))
    }
    @ViewBuilder private func gapNotice(_ all: [Timetable.Entry]) -> some View {
        let today = all.first.map { store.todayAt($0.o) } ?? ""
        let gaps = Timetable.scheduleGaps(all, today: today)
        if !gaps.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(gaps, id: \.from) { gap in
                    Label("\(BoardText.shortDate(gap.from)) ~ \(BoardText.shortDate(gap.to)) 시간표 미수집", systemImage: "calendar.badge.exclamationmark")
                }
                Text("이 기간에 운항하지 않는다는 뜻은 아닙니다. 공개 시간표를 아직 수집하지 못한 기간입니다.").foregroundStyle(Theme.label)
            }.font(.footnote).foregroundStyle(Theme.value)
        }
    }
    private func segment(_ e: Timetable.Entry, _ t: Timetable) -> some View {
        let next = upcoming(e)
        return VStack(alignment: .leading, spacing: 16) {
            periodLabel(e)
            HStack(alignment: .center, spacing: 10) {
                endpoint(code: e.o, city: t.koreanCity(e.o), time: e.dep ?? "--:--", alignment: .leading)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        dashes
                        Image(systemName: "airplane").font(.subheadline).foregroundStyle(Theme.pastelMint)
                        dashes
                    }
                    if let minutes = Timetable.durationMinutes(e) {
                        Text(Timetable.durationText(minutes)).font(.caption).foregroundStyle(Theme.label)
                    }
                }.frame(maxWidth: .infinity)
                endpoint(code: e.d, city: t.koreanCity(e.d), time: (e.arr ?? "--:--") + (e.arrDay > 0 ? " +\(e.arrDay)" : ""), alignment: .trailing)
            }
            Rectangle().fill(Theme.cardLine.opacity(0.5)).frame(height: 1)
            VStack(alignment: .leading, spacing: 10) {
                detail("기종", e.eq.map { code in Timetable.aircraftName(code).map { "\($0) · \(code)" } ?? code } ?? "공개 안 됨")
                HStack(alignment: .firstTextBaseline) {
                    Text("운항").foregroundStyle(Theme.label).frame(width: 72, alignment: .leading)
                    Text(e.days.count == 7 ? "매일" : "주 \(e.days.count)회").foregroundStyle(Theme.value)
                    Spacer(minLength: 8)
                    WeekStrip(days: e.days)
                }.font(.subheadline)
                    .accessibilityElement(children: .ignore).accessibilityLabel("운항 \(Timetable.weeklySummary(e.days))")
                detail("시차", Timetable.timeDifference(e))
                detail("운항 기간", "\(e.from) ~ \(e.to)")
                let home = store.todayAt(e.homeAirport)
                detail(e.dep != nil ? "다음 출발" : "다음 도착", next.map { BoardText.dateLabel($0, offset: $0 == home ? 0 : $0 == Timetable.shift(home, by: 1) ? 1 : 99) + " \(e.knownTime)" } ?? (ended(e) ? "운항 기간 종료" : "기간 내 없음"))
                if e.dep == nil || e.arr == nil {
                    Text(e.dep == nil ? "출발지 현지 시각은 공개되지 않았습니다(인천 도착 시각만 제공)." : "도착지 현지 시각은 공개되지 않았습니다(인천 출발 시각만 제공).")
                        .font(.footnote).foregroundStyle(Theme.label)
                }
                if e.arrDay > 0 { detail("도착일", "출발 다음날 도착") }
            }
        }
        .padding(16)
        .opacity(ended(e) ? 0.55 : 1)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardLine.opacity(0.6)))
    }
    private var dashes: some View {
        Line().stroke(Theme.label.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
    }
    private func endpoint(code: String, city: String, time: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(code).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(Theme.value)
            Text(city).font(.footnote).foregroundStyle(Theme.label).lineLimit(1)
            Text(time).font(.system(size: 20, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.peach)
        }.fixedSize()
    }
    private func detail(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).foregroundStyle(Theme.label).frame(width: 72, alignment: .leading)
            Text(value).foregroundStyle(Theme.value).monospacedDigit()
        }.font(.subheadline)
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: 0, y: rect.midY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) } }
}

/// Compact weekday strip: operating days bold with a thin accent underline, others faded.
private struct WeekStrip: View {
    let days: String
    var body: some View {
        HStack(spacing: 7) {
            ForEach(Array(["월", "화", "수", "목", "금", "토", "일"].enumerated()), id: \.offset) { i, name in
                let on = days.contains(String(i + 1))
                VStack(spacing: 3) {
                    Text(name).font(.system(size: 14, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.value : Theme.label.opacity(0.4))
                    Capsule().fill(on ? Theme.peach : .clear).frame(width: 12, height: 2)
                }
            }
        }
    }
}

/// Filter sheet: region or airline (one tab each); both filter the board and flight lookup.
struct FilterPicker: View {
    enum Tab: String, CaseIterable { case region = "지역", airline = "항공사" }
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = .region
    @State private var airlineQuery = ""
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("필터 종류", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).id(store.boardStyle)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if tab == .region { regionRows } else { airlineRows }
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .environment(\.defaultMinListRowHeight, 46)
            .listSectionSpacing(.compact)
            .navigationTitle("필터").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if store.regionID != nil || store.airlineID != nil {
                    ToolbarItem(placement: .topBarLeading) { Button("필터 해제") { store.regionID = nil; store.airlineID = nil } }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .presentationDetents([.fraction(0.7)])   // one height, no second drag step
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var regionRows: some View {
        let t = store.timetable
        let regions = t.activeRegions
        Section {
            row(name: "전체 지역", detail: "\(Set(t.flights.map(\.flightNumber)).count)편", selected: store.regionID == nil, last: regions.isEmpty) { store.regionID = nil; dismiss() }
            ForEach(regions) { region in
                row(name: region.name, detail: "\(t.flightCount(in: region))편", selected: store.regionID == region.id, last: region.id == regions.last?.id) {
                    store.regionID = region.id; dismiss()
                }
            }
        }
    }

    @ViewBuilder private var airlineRows: some View {
        let t = store.timetable
        let q = airlineQuery.trimmingCharacters(in: .whitespaces).uppercased()
        let list = store.airlineCounts.filter { q.isEmpty || $0.code.contains(q) || t.airlineName($0.code).contains(q) || (t.airlines[$0.code]?.first ?? "").contains(q) }
        let groups = [("국내 항공사", list.filter { Timetable.koreanAirlines.contains($0.code) }),
                      ("해외 항공사", list.filter { !Timetable.koreanAirlines.contains($0.code) })].filter { !$0.1.isEmpty }
        Section {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.label)
                TextField("", text: $airlineQuery, prompt: Text("항공사 이름·코드").foregroundStyle(Theme.label))
                    .autocorrectionDisabled().foregroundStyle(Theme.value)
            }.listRowBackground(Theme.field)
            row(name: "모든 항공사", detail: "\(store.airlineCounts.reduce(0) { $0 + $1.count })편", selected: store.airlineID == nil, last: true) { store.airlineID = nil; dismiss() }
        } footer: {
            Text("\(store.timetable.koreanCity(store.airport)) \(store.direction.korean) · \(BoardText.dateLabel(store.date, offset: store.dayOffset)) 기준 편수").foregroundStyle(Theme.label)
        }
        ForEach(groups, id: \.0) { title, items in
            Section(title) {
                ForEach(Array(items.enumerated()), id: \.element.code) { i, item in
                    row(name: t.airlineName(item.code), code: item.code, detail: "\(item.count)편", selected: store.airlineID == item.code, last: i == items.count - 1) {
                        store.airlineID = item.code; dismiss()
                    }
                }
            }
        }
        if list.isEmpty {
            Text("이 보드에 해당 항공사가 없습니다.").foregroundStyle(Theme.label).listRowBackground(Color.clear)
        }
    }

    private func row(name: String, code: String? = nil, detail: String, selected: Bool, last: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let code { Text(code).font(.system(.subheadline, design: .monospaced).weight(.bold)).foregroundStyle(Theme.label).frame(width: 30, alignment: .leading) }
                Text(name).foregroundStyle(Theme.value).lineLimit(1)
                Spacer()
                Text(detail).font(.subheadline).foregroundStyle(Theme.label)
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.pastelMint).padding(.leading, 6) }
            }.frame(minHeight: 46).contentShape(Rectangle())
        }
        .listRowBackground(Theme.card)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden, edges: last ? .all : .top)
        .listRowSeparatorTint(Theme.cardLine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct AirportPicker: View {
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var expanded: Set<String> = []   // regions start collapsed
    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.title) { group in
                    let open = query.nonEmpty != nil || expanded.contains(group.title)
                    Section {
                        header(group.title, codes: group.codes, open: open)
                        if open { ForEach(group.codes, id: \.self) { code in row(code) } }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .environment(\.defaultMinListRowHeight, 46)
            .listSectionSpacing(.compact)
            .searchable(text: $query, prompt: "공항 코드·도시")
            .navigationTitle("공항 선택").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
    /// Tappable region row that expands or collapses its airports.
    private func header(_ title: String, codes: [String], open: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                if expanded.contains(title) { expanded.remove(title) } else { expanded.insert(title) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Theme.value)
                if codes.contains(store.airport) {
                    Text(store.airport).font(.system(.subheadline, design: .monospaced).weight(.bold)).foregroundStyle(Theme.pastelMint)
                }
                Spacer()
                Text("\(codes.count)곳").font(.subheadline).foregroundStyle(Theme.label)
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(Theme.label)
                    .rotationEffect(.degrees(open ? 0 : -90))
            }.frame(minHeight: 50).contentShape(Rectangle())
        }
        .listRowBackground(Theme.card)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .disabled(query.nonEmpty != nil)
        .accessibilityLabel("\(title), 공항 \(codes.count)곳, \(open ? "펼쳐짐" : "접힘")")
        .accessibilityHint(open ? "누르면 접습니다" : "누르면 펼칩니다")
    }
    private func row(_ code: String) -> some View {
                Button {
                    store.airport = code; dismiss()
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(code).font(.system(.body, design: .monospaced).weight(.bold)).frame(width: 48, alignment: .leading)
                        Text(store.timetable.koreanCity(code)).foregroundStyle(Theme.value)
                        Text(store.timetable.city(code)).font(.footnote).foregroundStyle(Theme.label).lineLimit(1)
                        Spacer(minLength: 4)
                        if code == store.airport { Image(systemName: "checkmark").foregroundStyle(Theme.pastelMint) }
                    }.frame(minHeight: 46).contentShape(Rectangle())
                }.foregroundStyle(Theme.value).listRowBackground(Theme.card)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    }
    private var groups: [(title: String, codes: [String])] {
        let codes = filtered
        let regions = store.timetable.regions ?? []
        var groups = regions.map { region in (title: region.name, codes: codes.filter { region.airports.contains($0) }) }
        let grouped = Set(regions.flatMap(\.airports))
        groups.append((title: "기타", codes: codes.filter { !grouped.contains($0) }))
        return groups.filter { !$0.codes.isEmpty }
    }
    private var filtered: [String] {
        let codes = store.timetable.airportCodes
        guard let q = query.nonEmpty?.uppercased() else { return codes }
        return codes.filter { $0.contains(q) || store.timetable.city($0).contains(q) || store.timetable.koreanCity($0).contains(q) }
    }
}

struct InfoView: View {
    @EnvironmentObject private var store: BoardStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(SharedRadar.disclaimer)
                }
                Section("수집한 시간표") {
                    ForEach(store.timetable.sources, id: \.airline) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(store.timetable.airlines[source.airline]?.last ?? source.airline) · \(source.collectedAt) 수집").font(.subheadline.weight(.semibold))
                            Text(source.note).font(.caption).foregroundStyle(Theme.label)
                            if let url = URL(string: source.url) { Link("공식 운항 정보 출처", destination: url).font(.caption) }
                        }
                    }
                    Text("시각은 모두 해당 공항의 현지 시각입니다. 직항·자사 운항편만 포함하며 공동운항(코드셰어) 편명은 빠져 있습니다. 게이트·지연·결항 정보는 없습니다.")
                }
                Section("보드 스타일") {
                    Picker("보드 스타일", selection: $store.boardStyle) {
                        Text("기본").tag(BoardStore.BoardStyle.standard)
                        Text("클래식 전광판").tag(BoardStore.BoardStyle.classic)
                    }.pickerStyle(.segmented).id(store.boardStyle)
                    Text("클래식은 검정 바탕에 노란 목적지, 한 줄 행으로 보여 줍니다. 항공사·소요 시간은 편을 눌러 상세에서 확인하세요.")
                        .foregroundStyle(Theme.label)
                }
                Section("개인정보") {
                    Text("이 앱은 인터넷에 연결하지 않으며 위치·검색어·사용 기록을 수집하거나 전송하지 않습니다. 선택한 공항만 기기에 저장합니다.")
                    Link("개인정보 처리방침", destination: URL(string: "https://outinletter.github.io/privacy-policy/kalradar.html")!)
                }
                Section { Text("\(SharedRadar.appName) \(SharedRadar.version)").foregroundStyle(Theme.label) }
            }
            .font(.caption).foregroundStyle(Theme.value).listRowBackground(Theme.card)
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle("안내").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("완료") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}

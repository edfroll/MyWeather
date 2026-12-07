import SwiftUI

enum PagerVariant: String, CaseIterable, Identifiable {
    case tabView = "A · TabView"
    case scrollPaging = "B · ScrollView"

    var id: Self { self }
}

enum GestureAttachment: String, CaseIterable, Identifiable {
    case highPriority = "high"
    case simultaneous = "simultaneous"
    case plain = "gesture"
    case uikit = "UIKit"

    var id: Self { self }
}

/// MW-33 sandbox: chart pan inside a pager. Never merged into develop (docs/tasks/MW-33.md, D-1).
struct GesturePrototypeView: View {
    @State private var pager: PagerVariant = .tabView
    @State private var attachment: GestureAttachment = .highPriority
    @State private var isChartPanning = false
    @State private var tabSelection = 0
    @State private var scrollPage: Int? = 0

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 8) {
            Picker("Pager", selection: $pager) {
                ForEach(PagerVariant.allCases) { Text(verbatim: $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Gesture", selection: $attachment) {
                ForEach(GestureAttachment.allCases) { Text(verbatim: $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(verbatim: statusLine)
                .font(.caption.monospaced())
            pagerView
        }
        .padding(.top, 8)
    }

    private var currentPage: Int {
        switch pager {
        case .tabView: tabSelection
        case .scrollPaging: scrollPage ?? 0
        }
    }

    private var statusLine: String {
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        return "\(system) · page \(currentPage + 1) · chartPanning \(isChartPanning)"
    }

    @ViewBuilder
    private var pagerView: some View {
        switch pager {
        case .tabView:
            TabView(selection: $tabSelection) {
                ForEach(0..<pageCount, id: \.self) { index in
                    PrototypePage(index: index, attachment: attachment, isChartPanning: $isChartPanning)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
        case .scrollPaging:
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        PrototypePage(index: index, attachment: attachment, isChartPanning: $isChartPanning)
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrollPage)
            .scrollIndicators(.hidden)
            .scrollDisabled(isChartPanning)
        }
    }
}

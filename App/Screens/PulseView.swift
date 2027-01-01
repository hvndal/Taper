import SwiftUI
import PrismCore

/// Official GDACS notices that include a location.
struct PulseView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let notices = model.notices
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Official notices that include a location. Tap one to see it on the globe.")
                    .font(.prismBody)
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 12)
                if notices.isEmpty {
                    placeholder
                } else {
                    ForEach(notices) { notice in row(notice) }
                    Text("Green is the lowest of three GDACS alert levels: green, orange, red.")
                        .font(.prismLabel)
                        .foregroundStyle(Theme.tertiary)
                        .padding(Theme.margin)
                }
            }
        }
        .refreshable { await model.refresh(force: true) }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.snapshots[.gdacs] != nil {
            message("GDACS lists no located notices right now.")
        } else if model.isRefreshing {
            ForEach(0..<5, id: \.self) { _ in ShimmerRow() }
        } else {
            message(model.isOffline
                    ? "You are offline and no notices are saved."
                    : (model.statuses[.gdacs]?.message ?? "GDACS has not been reached yet."))
            PrismButton("Try again", style: .secondary) {
                Task { await model.refresh(force: true) }
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    private func message(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.prismBody)
            .foregroundStyle(Theme.primary)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 12)
    }

    private func row(_ notice: GeoEvent) -> some View {
        let time = notice.time.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated).hour().minute())
        return Button {
            model.lens = .earth
            model.select(notice)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: notice.kind.prismSymbol)
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: notice.title)
                        .font(.prismBodyStrong)
                        .foregroundStyle(Theme.primary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    Text(verbatim: "GDACS, \(time) UTC")
                        .font(.prismLabel)
                        .foregroundStyle(Theme.secondary)
                    if typeSize.isAccessibilitySize, let level = notice.severity {
                        Text(verbatim: level).font(.prismData).foregroundStyle(Theme.primary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize, let level = notice.severity {
                    Text(verbatim: level)
                        .font(.prismData)
                        .foregroundStyle(Theme.primary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .pressable()
    }
}

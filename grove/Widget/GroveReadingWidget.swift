import SwiftUI
import UIKit
import WidgetKit

struct ReadingEntry: TimelineEntry {
    let date: Date
    let snapshot: ReadingSnapshot?
}

/// Shows what the app last wrote. The app asks for a new timeline when that
/// changes, so there is nothing to refresh on a schedule.
struct ReadingProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReadingEntry {
        ReadingEntry(date: .now, snapshot: Self.example)
    }

    func getSnapshot(in context: Context, completion: @escaping (ReadingEntry) -> Void) {
        let stored = ReadingSnapshotFile.shared?.read()
        completion(ReadingEntry(date: .now, snapshot: context.isPreview ? (stored ?? Self.example) : stored))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReadingEntry>) -> Void) {
        let entry = ReadingEntry(date: .now, snapshot: ReadingSnapshotFile.shared?.read())
        completion(Timeline(entries: [entry], policy: .never))
    }

    private static let example = ReadingSnapshot(
        id: UUID(),
        title: "The piece you are reading",
        about: "One line on what it is about.",
        minutesLeft: 8,
        progress: 0.4
    )
}

struct ReadingWidgetView: View {
    let snapshot: ReadingSnapshot?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .multilineTextAlignment(.leading)
            .containerBackground(.background, for: .widget)
            .widgetURL(snapshot?.url)
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot {
            switch family {
            case .accessoryRectangular: lockScreen(snapshot)
            case .systemMedium: medium(snapshot)
            default: small(snapshot)
            }
        } else {
            Text("Open Grove to pick something to read.")
                .font(.custom("IBMPlexSans-Regular", size: 14, relativeTo: .subheadline))
                .foregroundStyle(.secondary)
        }
    }

    private func lockScreen(_ snapshot: ReadingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title(snapshot, size: 15, lines: 2)
            time(snapshot)
        }
        .accessibilityElement(children: .combine)
    }

    private func small(_ snapshot: ReadingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            title(snapshot, size: 18, lines: 4)
            Spacer(minLength: 0)
            time(snapshot)
        }
        .accessibilityElement(children: .combine)
    }

    private func medium(_ snapshot: ReadingSnapshot) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                title(snapshot, size: 18, lines: 2)
                if let about = snapshot.about {
                    Text(about)
                        .font(.custom("IBMPlexSans-Regular", size: 13, relativeTo: .footnote))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .privacySensitive()
                }
                Spacer(minLength: 0)
                time(snapshot)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let picture = snapshot.picture.flatMap(UIImage.init(data:)) {
                ReadingPicture(image: Image(uiImage: picture), progress: snapshot.progress)
                    .frame(width: 100)
                    .frame(maxHeight: .infinity)
                    .privacySensitive()
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// What someone reads is theirs. When the phone is set to hide widgets
    /// while locked, the title is covered and only the time stays.
    private func title(_ snapshot: ReadingSnapshot, size: CGFloat, lines: Int) -> some View {
        Text(snapshot.title)
            .font(.custom("Newsreader-Medium", size: size, relativeTo: .headline))
            .foregroundStyle(.primary)
            .lineLimit(lines)
            .privacySensitive()
    }

    private func time(_ snapshot: ReadingSnapshot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "book")
                .font(.system(size: 12, weight: .medium))
                .accessibilityHidden(true)
            Text(snapshot.time ?? "Read")
                .font(.custom("IBMPlexMono-Regular", size: 12, relativeTo: .caption))
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }
}

/// In color as far as the piece was read, pale grey after it, like
/// `DeskPicture` in the app.
struct ReadingPicture: View {
    let image: Image
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                fill(proxy.size).saturation(0).opacity(0.42)
                fill(proxy.size)
                    .mask(alignment: .leading) { Rectangle().frame(width: proxy.size.width * progress) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func fill(_ size: CGSize) -> some View {
        image
            .resizable()
            // On a tinted Home Screen a picture would otherwise be a flat block.
            .widgetAccentedRenderingMode(.desaturated)
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

@main
struct GroveReadingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ReadingSnapshot.widgetKind, provider: ReadingProvider()) { entry in
            ReadingWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Keep Reading")
        .description("The first piece on your desk.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

import ActivityKit
import SwiftUI
import WidgetKit

private struct Badge: View {
    let size: CGFloat
    var body: some View {
        SkydiveEmblem(size:size,compact:true)
    }
}

@main struct SkydiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:SkydiveAttributes.self) { context in
            HStack(spacing:14) {
                Badge(size:48)
                VStack(alignment:.leading,spacing:3) {
                    Text("Skydive").font(.headline)
                    if !context.isStale, let reply = context.state.reply {
                        Text(verbatim:reply).font(.subheadline.weight(.medium)).lineLimit(4).privacySensitive()
                    } else {
                        Text(context.isStale ? "Skydive stopped updating" : context.state.phase.title)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.secondary)
            }.padding(18)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Badge(size:40) }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing:3) {
                        Text("Skydive").font(.headline)
                        Text(context.isStale ? "Skydive stopped updating" : context.state.phase.title)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.isStale, let reply = context.state.reply {
                        Text(verbatim:reply).font(.subheadline.weight(.semibold)).lineLimit(4)
                            .frame(maxWidth:.infinity,alignment:.leading).privacySensitive()
                    }
                }
            } compactLeading: {
                Badge(size:22)
            } compactTrailing: {
                if context.isStale {
                    Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.orange)
                        .accessibilityLabel("Skydive stopped updating")
                } else if context.state.phase == .sharing, context.state.reply != nil {
                    Image(systemName:"bubble.left.fill").font(.caption2).foregroundStyle(.cyan)
                        .accessibilityLabel("Sharing · Skydive reply")
                } else if context.state.phase == .sharing {
                    Circle().fill(.cyan).frame(width:8,height:8).accessibilityLabel("Sharing")
                } else if context.state.phase.isSharing {
                    Circle().fill(.orange).frame(width:8,height:8)
                        .accessibilityLabel("Sharing · \(context.state.phase.title)")
                } else {
                    Image(systemName:"pause.fill").font(.caption2).foregroundStyle(.secondary)
                }
            } minimal: {
                Badge(size:22)
            }
        }
    }
}

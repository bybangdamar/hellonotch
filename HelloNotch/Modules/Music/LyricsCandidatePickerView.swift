import SwiftUI

struct LyricsCandidatePickerView: View {
    @ObservedObject var store: MusicStore
    let accentColor: Color
    let showPreviewLine: Bool
    let onDismiss: () -> Void

    @State private var isAutoHovered = false
    @State private var hoveredCandidateID: String? = nil
    @State private var isSkeletonPulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
                .opacity(0.6)

            autoMatchRow
            Divider()
                .opacity(0.45)

            candidatesSectionHeader
            contentBody
        }
        .frame(width: 340)
        .padding(.vertical, 6)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Choose Lyrics")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                store.reloadLyrics()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.84))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.primary.opacity(0.07),
                hoverBackground: Color.primary.opacity(0.15)
            ))
            .disabled(store.lyricsState == .loading || store.currentTrack == nil)
            .help("Reload Lyrics")
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var candidatesSectionHeader: some View {
        HStack(spacing: 8) {
            Text(
                store.lyricsCandidates.isEmpty
                    ? "Available Versions"
                    : "Available Versions (\(store.lyricsCandidates.count))"
            )
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)

            Spacer()

            Button {
                store.loadLyricsCandidatesIfNeeded(force: true)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                        .font(.system(size: 9, weight: .semibold))
                    Text("Fetch Latest")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.primary.opacity(0.05),
                hoverBackground: Color.primary.opacity(0.12),
                normalForeground: .secondary,
                hoverForeground: .primary
            ))
            .disabled(store.isLoadingLyricsCandidates || store.currentTrack == nil)
            .help("Fetch the latest lyrics list from LRCLIB")
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private var autoMatchRow: some View {
        let isActive = !store.isUsingManualLyricsOverride

        return Button {
            store.resetLyricsToAuto()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? accentColor : .secondary)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Auto (Best Match)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("Uses LRCLIB automatic matching")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accentColor)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isActive
                            ? accentColor.opacity(isAutoHovered ? 0.18 : 0.10)
                            : Color.primary.opacity(isAutoHovered ? 0.08 : 0.0)
                    )
            )
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isAutoHovered = hovering
        }
        .animation(.easeOut(duration: 0.12), value: isAutoHovered)
        .pointerOnHover()
    }

    @ViewBuilder
    private var contentBody: some View {
        if store.isLoadingLyricsCandidates {
            skeletonList
        } else if let error = store.lyricsCandidatesError, store.lyricsCandidates.isEmpty {
            VStack(spacing: 8) {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    store.loadLyricsCandidatesIfNeeded(force: true)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .pointerOnHover()
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .padding(.horizontal, 12)
        } else if store.lyricsCandidates.isEmpty {
            Text("No lyrics candidates found on LRCLIB.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 220)
                .padding(.horizontal, 12)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 2) {
                    ForEach(store.lyricsCandidates) { candidate in
                        candidateRow(candidate)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(minHeight: 220, idealHeight: 280, maxHeight: 300)
        }
    }

    private var skeletonList: some View {
        let titleWidths: [CGFloat] = [148, 122, 164, 136, 154]
        let metaWidths: [CGFloat] = [180, 144, 196, 160, 172]

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { idx in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.14))
                                .frame(width: titleWidths[idx], height: 11)
                            Capsule()
                                .fill(Color.primary.opacity(0.10))
                                .frame(width: 44, height: 12)
                        }

                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(Color.primary.opacity(0.09))
                            .frame(width: metaWidths[idx], height: 9)

                        if showPreviewLine {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                                .frame(width: 210, height: 8.5)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
            .padding(.vertical, 4)
        }
        .frame(minHeight: 220, idealHeight: 280, maxHeight: 300)
        .opacity(isSkeletonPulse ? 0.42 : 0.92)
        .animation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true), value: isSkeletonPulse)
        .onAppear { isSkeletonPulse = true }
        .onDisappear { isSkeletonPulse = false }
    }

    private func candidateRow(_ candidate: LyricsCandidate) -> some View {
        let isActive = candidate.lrclibID != nil && candidate.lrclibID == store.activeLyricsLRCLIBID
        let isHovered = hoveredCandidateID == candidate.id

        return Button {
            store.selectManualLyricsCandidate(candidate)
        } label: {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(candidate.trackName.isEmpty ? "Untitled" : candidate.trackName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        statusBadge(for: candidate.kind)
                    }

                    HStack(spacing: 5) {
                        Text(candidate.formattedDuration)
                            .monospacedDigit()
                        if !candidate.albumName.isEmpty {
                            Text("·")
                            Text(candidate.albumName)
                                .lineLimit(1)
                        } else if !candidate.artistName.isEmpty {
                            Text("·")
                            Text(candidate.artistName)
                                .lineLimit(1)
                        }
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)

                    if showPreviewLine, let preview = candidate.firstLyricPreview, !preview.isEmpty {
                        Text(preview)
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(.secondary.opacity(0.85))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accentColor)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isActive
                            ? accentColor.opacity(isHovered ? 0.18 : 0.12)
                            : Color.primary.opacity(isHovered ? 0.08 : 0.0)
                    )
            )
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredCandidateID = candidate.id
            } else if hoveredCandidateID == candidate.id {
                hoveredCandidateID = nil
            }
        }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .pointerOnHover()
    }

    private func statusBadge(for kind: LyricsPayloadKind) -> some View {
        let tint: Color
        let label: String
        switch kind {
        case .synced:
            tint = accentColor
            label = "Synced"
        case .plain:
            tint = .secondary
            label = "Plain"
        case .instrumental:
            tint = .orange
            label = "Instrumental"
        case .notFound:
            tint = .secondary
            label = "None"
        }

        return Text(label)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill(tint.opacity(0.14))
            )
    }
}

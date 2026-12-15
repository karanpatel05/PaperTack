import PaperTackCore
import PaperTackSync
import SwiftUI

/// The iCloud card at the foot of the sidebar on iPad and Mac.
///
/// It says only what the sync controller says. A build made without an
/// iCloud container has nothing to sync with, and the card says that rather
/// than showing a status it cannot have.
struct CloudSyncCard: View {
    let session: LibrarySession
    /// Opens the sync settings.
    let action: () -> Void

    private var configured: CloudSyncController? {
        guard let sync = session.sync, sync.availability != .notConfigured else { return nil }
        return sync
    }

    private var statusTitle: String { configured?.status.title ?? L10n.homeSyncNotSetUp }
    private var statusSymbol: String { configured?.status.symbol ?? "icloud.slash" }
    private var statusTint: Color { configured?.status.tint ?? Theme.secondaryText }

    private var titleFont: Font { .app(.footnote, weight: .semibold) }
    private var statusFont: Font { .app(.caption2) }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.syncSettingsTitle).font(titleFont)
                .foregroundStyle(Theme.navy)
            Text(statusTitle).font(statusFont).foregroundStyle(statusTint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The card's row: the status symbol, the words, the chevron. Without
    /// the symbol the words have its room as well.
    private func row(showsSymbol: Bool) -> some View {
        HStack(spacing: 10) {
            if showsSymbol {
                Image(systemName: statusSymbol).font(.title3).foregroundStyle(statusTint)
                    .frame(minWidth: 28).accessibilityHidden(true)
                WholeWords(texts: [(L10n.syncSettingsTitle, titleFont), (statusTitle, statusFont)]) { words }
            } else {
                words
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.secondaryText).accessibilityHidden(true)
        }
    }

    var body: some View {
        Button(action: action) {
            // The symbol stays beside the words only while every word fits
            // there whole. In French "Synchronisation" did not, in the narrow
            // sidebar at XXL and XXXL and in the wide one at the largest
            // accessibility size, and broke as "Synchronisatio" / "n iCloud"
            // (2026-12-08). The words then have the row: the status is still
            // said in words, in its colour.
            ViewThatFits(in: .horizontal) {
                row(showsSymbol: true)
                row(showsSymbol: false)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.syncSettingsTitle)
        .accessibilityValue(statusTitle)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("sidebar-sync")
    }
}

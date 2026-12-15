import PaperTackCore
import PaperTackRender
import PaperTackStore
import SwiftUI

/// The Templates gallery: ready-made documents (`DocumentTemplate`) to start
/// a notebook from. Category chips, a grid of cards that each show the
/// template's real first page, and a preview of every page with Use Template.
///
/// The chrome is the app's quiet one (`docs/CLEAN_NATIVE_DESIGN.md`): a
/// paper-white ground, white cards with hairlines, violet only on the chosen
/// chip and the primary button. The colour is on the pages.
///
/// Goes inside a navigation stack: the New Notebook sheet pushes it, and
/// `TemplateGallerySheet` shows it by itself.
struct TemplateGalleryView: View {
    let model: LibraryModel
    /// Called with the new notebook once it exists. The caller closes what
    /// presented the gallery and opens the notebook.
    let created: (ItemID) -> Void
    /// Nil is All.
    @State private var category: DocumentTemplate.Category?
    @State private var previewing: DocumentTemplate?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Under All, the categories the first-launch answer suggests come
    /// first; a chosen category shows its own templates as always.
    private var templates: [DocumentTemplate] {
        let all = DocumentTemplate.templates(in: category)
        guard category == nil, !suggested.isEmpty else { return all }
        return all.filter { suggested.contains($0.category) } + all.filter { !suggested.contains($0.category) }
    }

    private var suggested: [DocumentTemplate.Category] { FirstLaunch.suggestedCategories(FirstLaunch.chosenUses) }

    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: Theme.Space.sm, alignment: .top)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                chips
                LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.sm) {
                    ForEach(templates) { template in
                        Button { previewing = template } label: {
                            TemplateCard(template: template, suggested: suggested.contains(template.category))
                        }
                            .buttonStyle(PremiumButtonStyle())
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(template.title)
                            .accessibilityValue(template.category.title + ", " + L10n.pageCount(template.pages.count))
                            .accessibilityHint(template.detail)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("template-card-\(template.rawValue)")
                    }
                }
                Text(L10n.galleryFooter)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("template-gallery-footer")
            }
            .padding(Theme.Space.md)
        }
        .accessibilityIdentifier("template-gallery")
        .background(Theme.libraryBackground)
        .navigationTitle(L10n.galleryTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(item: $previewing) { template in
            TemplatePreviewView(template: template, model: model, created: created)
        }
    }

    /// All, then each category that has a template. One row that scrolls
    /// sideways; at accessibility sizes one chip a row, so no name is cut.
    @ViewBuilder private var chips: some View {
        let all: [DocumentTemplate.Category?] = [nil] + DocumentTemplate.categories.map { $0 }
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.xs) { ForEach(all, id: \.self) { chip($0) } }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L10n.galleryCategories)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.xs) { ForEach(all, id: \.self) { chip($0) } }
                    .padding(.vertical, 2)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.galleryCategories)
            .accessibilityIdentifier("template-categories")
        }
    }

    /// A category chip's words: on `Theme.selection` when it is chosen, where
    /// `deepAccent` was 3.51:1 at night (QA 3, 2026-12-13).
    static func chipTextColour(selected: Bool) -> Color { selected ? Theme.accentOnTint : Theme.primaryText }

    private func chip(_ value: DocumentTemplate.Category?) -> some View {
        let selected = category == value
        return Button { category = value } label: {
            Text(value?.title ?? L10n.galleryAll)
                .font(.app(.subheadline, weight: .medium))
                .foregroundStyle(Self.chipTextColour(selected: selected))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(minHeight: 36)
                .background(selected ? Theme.selection : Theme.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(selected ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(PremiumButtonStyle())
        .accessibilityIdentifier("template-category-\(value?.rawValue ?? "all")")
        .accessibilityValue(selected ? L10n.selectionOn : L10n.selectionOff)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// One template in the gallery: its first page on a well of its own tint,
/// its name, and its category and length.
private struct TemplateCard: View {
    let template: DocumentTemplate
    /// Suggested by the first-launch answer: said in the caption.
    var suggested = false
    @Environment(\.colorScheme) private var colorScheme
    private static let sheetStep: CGFloat = 3

    /// The page's own light tint behind the paper; in the dark, the neutral
    /// well every thumbnail has, so a pastel does not glow.
    private var well: Color {
        guard colorScheme == .light, let first = template.pages.first,
              let tint = PageTemplateLayout.palette(for: first)?.band else { return Theme.raised }
        return Color(red: tint.red, green: tint.green, blue: tint.blue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            TemplatePageImage(page: template.pages[0], detail: .card)
                .paperStack(pages: template.pages.count, step: Self.sheetStep)
                // Every card keeps room for two sheets behind its page, so a
                // one-page template's picture is the size of a report's and
                // the names under them line up.
                .padding([.trailing, .bottom], Self.sheetStep * CGFloat(2 - min(max(template.pages.count - 1, 0), 2)))
                .padding(Theme.Space.sm)
                .frame(maxWidth: .infinity)
                .background(well, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
            VStack(alignment: .leading, spacing: 2) {
                Text(template.title)
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text((suggested ? L10n.gallerySuggested + " · " : "") + template.category.title + " · " + L10n.pageCount(template.pages.count))
                    .font(.app(.caption))
                    .foregroundStyle(Theme.secondaryText)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Space.xxs)
        }
        .padding(Theme.Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.border, lineWidth: 1) }
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }
}

/// Every page of a template as it will be made, what is on them in a line,
/// and Use Template, which makes the notebook and hands it to `created`.
struct TemplatePreviewView: View {
    let template: DocumentTemplate
    let model: LibraryModel
    let created: (ItemID) -> Void
    @State private var saving = false
    @State private var failed = false
    @State private var proFeature: ProFeature?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                Text(template.detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("template-detail")
                ForEach(Array(template.pages.enumerated()), id: \.offset) { index, page in
                    TemplatePageImage(page: page, detail: .full)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .accessibilityElement()
                        .accessibilityLabel(page.notebookTitle)
                        .accessibilityValue(L10n.pageCounter(index + 1, template.pages.count))
                        .accessibilityAddTraits(.isImage)
                        .accessibilityIdentifier("template-preview-page-\(index + 1)")
                }
            }
            .padding(Theme.Space.md)
        }
        .background(Theme.libraryBackground)
        .safeAreaInset(edge: .bottom) { useBar }
        .navigationTitle(template.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(L10n.genericErrorTitle, isPresented: $failed) {
            Button(L10n.ok) {}
        } message: { Text(L10n.saveFailed) }
        .proPaywall($proFeature)
    }

    private var useBar: some View {
        Button { Task { await use() } } label: {
            Text(L10n.galleryUse)
                .font(.app(.headline))
                .foregroundStyle(.white)
                // "Utiliser ce modèle" takes two lines at the largest text sizes.
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 28)
                .padding(.vertical, Theme.Space.xs)
                .background(Theme.filledAction, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
        }
        .buttonStyle(PremiumButtonStyle())
        .disabled(saving)
        .accessibilityIdentifier("template-use")
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Space.md).padding(.vertical, Theme.Space.sm)
        .background(Theme.libraryBackground)
        .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 1) }
    }

    private func use() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            created(try await model.createNotebook(from: template))
        } catch let error as ProAccessError { proFeature = error.feature } catch { failed = true }
    }
}

/// The gallery by itself, as a sheet: from Home's Templates card and the
/// File menu.
struct TemplateGallerySheet: View {
    let model: LibraryModel
    let created: (ItemID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TemplateGalleryView(model: model) { id in
                created(id)
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.cancel) { dismiss() }
                        .accessibilityIdentifier("template-gallery-cancel")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 720, minHeight: 520, idealHeight: 680)
        #endif
    }
}

/// Presents the gallery when `LibraryModel.isShowingTemplates` is set, and
/// opens the notebook it made once the sheet has closed. Attached once, with
/// the library's other presentations.
struct TemplateGalleryPresentation: ViewModifier {
    @Bindable var model: LibraryModel
    @State private var createdItemID: ItemID?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $model.isShowingTemplates, onDismiss: openCreated) {
                TemplateGallerySheet(model: model) { createdItemID = $0 }
            }
            #if DEBUG
            // Screenshot hook: `-PaperTackDebugShowTemplates YES` opens the gallery.
            .task {
                if UserDefaults.standard.bool(forKey: "PaperTackDebugShowTemplates") { model.isShowingTemplates = true }
            }
            #endif
    }

    private func openCreated() {
        guard let id = createdItemID else { return }
        createdItemID = nil
        model.open(id)
    }
}

/// A page of a template as a picture: the paper with its headings in the
/// reader's language, drawn by the renderer that draws the real page.
struct TemplatePageImage: View {
    enum Detail: Hashable {
        /// A card's thumbnail.
        case card
        /// The preview, read at full width.
        case full

        var pixelsPerPoint: CGFloat { self == .card ? 0.9 : 2.2 }
    }

    let page: PageTemplate
    let detail: Detail
    @State private var image: CGImage?

    private var size: CGSize { LibraryStore.notebookPageSize }

    var body: some View {
        ZStack {
            // Paper is white in both appearances, like the pages themselves.
            Rectangle().fill(Color.white)
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: detail == .card ? 3 : Theme.Radius.small))
        .overlay {
            RoundedRectangle(cornerRadius: detail == .card ? 3 : Theme.Radius.small)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
        }
        .shadow(color: Theme.paperShadow.opacity(0.5), radius: detail == .card ? 2 : 6, y: detail == .card ? 1 : 3)
        .task(id: page) { image = await TemplatePagePictures.picture(of: page, detail: detail, size: size) }
    }
}

/// The gallery's pictures, drawn once each. There are a dozen or so pages in
/// two sizes, and they change only with the app's language, which restarts it.
@MainActor enum TemplatePagePictures {
    private struct Key: Hashable {
        let page: PageTemplate
        let detail: TemplatePageImage.Detail
    }

    private static var pictures: [Key: CGImage] = [:]

    static func picture(of page: PageTemplate, detail: TemplatePageImage.Detail, size: CGSize) async -> CGImage? {
        let key = Key(page: page, detail: detail)
        if let hit = pictures[key] { return hit }
        // The words are looked up here; the drawing happens off the main thread.
        let headings = TemplateHeadings.textBoxes(for: page, size: size)
        let scale = detail.pixelsPerPoint
        let drawn = await Task.detached(priority: .userInitiated) {
            try? PageRenderer.templatePreview(page, size: size, textBoxes: headings, pixelsPerPoint: scale)
        }.value
        if let drawn { pictures[key] = drawn }
        return drawn
    }
}

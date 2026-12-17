import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Files to hand to the system's share UI, once.
struct ShareRequest: Identifiable, Equatable {
    let id = UUID()
    let files: [URL]
}

/// Opens the system share UI from code, anchored to the view it is attached
/// to, and reports whether something was shared.
///
/// `ShareLink` opens only on its own tap, which comes too early when the file
/// has to be made first: that left the export sheet asking for Share twice.
/// Attach this behind the control that asked for the share, so on iPad and
/// Mac the share UI points at it.
///
/// `finished(true)` comes once a share target has the files, `finished(false)`
/// when the share UI was dismissed without one, or could not be shown. Callers
/// keep the files until then: a target can still be reading them while its UI
/// is up. `presented` comes once the share UI is on screen: the first one of a
/// launch took about 3.7 s on the 13-inch iPad, and a caller says so meanwhile
/// (Export's Share, the PM, 2026-12-16). The request stays set until the share
/// UI is gone, so a caller can keep its button off until then.
struct SystemSharePresenter: View {
    @Binding var request: ShareRequest?
    let finished: (Bool) -> Void
    var presented: () -> Void = {}

    var body: some View {
        Anchor(request: $request, finished: finished, presented: presented)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#if os(iOS)
private struct Anchor: UIViewRepresentable {
    @Binding var request: ShareRequest?
    let finished: (Bool) -> Void
    let presented: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard let request, context.coordinator.shownID != request.id else { return }
        context.coordinator.shownID = request.id
        let finished = finished, presented = presented
        let clear = { self.request = nil }
        // Present after this update pass: SwiftUI is still laying out.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.debugDelay) {
            // A copy of this view that is not on screen (a layout ViewThatFits
            // measured but did not draw, at the accessibility sizes) leaves the
            // request to the copy that is: ending it here could end it before
            // the drawn one showed the sheet.
            guard var top = view.window?.rootViewController else { return }
            // The window's root is already presenting the sheet this sits in,
            // so present from whatever is on top, or UIKit refuses quietly.
            while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
            // UIKit refuses quietly to present from a controller that is still
            // coming or going, or already showing something on its way out:
            // the request ends then, so the caller's button comes back.
            if top.isBeingPresented || top.isBeingDismissed || top.presentedViewController != nil {
                clear(); finished(false); return
            }
            let controller = UIActivityViewController(activityItems: request.files, applicationActivities: nil)
            // Required on iPad, where the share UI is a popover: without a
            // source UIKit raises an exception.
            controller.popoverPresentationController?.sourceView = view
            controller.popoverPresentationController?.sourceRect = view.bounds
            controller.completionWithItemsHandler = { _, completed, _, _ in
                clear()
                finished(completed)
            }
            top.present(controller, animated: true) { presented() }
        }
    }

    /// Debug builds only: `-PaperTackDebugShareDelay <seconds>` holds the
    /// share sheet back, as the first one of a launch took about 3.7 s on the
    /// 13-inch iPad, so a UI test can see what its caller does meanwhile.
    private static var debugDelay: TimeInterval {
        #if DEBUG
        UserDefaults.standard.double(forKey: "PaperTackDebugShareDelay")
        #else
        0
        #endif
    }

    final class Coordinator {
        var shownID: UUID?
    }
}
#else
private struct Anchor: NSViewRepresentable {
    @Binding var request: ShareRequest?
    let finished: (Bool) -> Void
    let presented: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard let request, context.coordinator.shownID != request.id else { return }
        context.coordinator.shownID = request.id
        let coordinator = context.coordinator
        coordinator.finish = { shared in
            self.request = nil
            finished(shared)
        }
        // The picker closes when a service is chosen, and a service need not
        // say when it is done: the request ends with the picker, so the
        // caller's button comes back, and `finish` waits for the service.
        coordinator.pickerClosed = { self.request = nil }
        let presented = presented
        DispatchQueue.main.async {
            guard view.window != nil else { coordinator.finish?(false); return }
            let picker = NSSharingServicePicker(items: request.files)
            picker.delegate = coordinator
            picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
            presented()
        }
    }

    /// Hears both the picker (a service chosen, or none) and the service it
    /// hands the files to (sent, or failed), so the files outlive the share.
    final class Coordinator: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
        var shownID: UUID?
        var finish: ((Bool) -> Void)?
        var pickerClosed: (() -> Void)?

        func sharingServicePicker(_ picker: NSSharingServicePicker, delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
            self
        }

        func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
            if service == nil { done(false) } else { pickerClosed?() }
        }

        func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
            done(true)
        }

        func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
            done(false)
        }

        private func done(_ shared: Bool) {
            let finish = finish
            self.finish = nil
            finish?(shared)
        }
    }
}
#endif

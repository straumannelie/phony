import SwiftUI
import UIKit

struct SheetDismissAttempt: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Watcher { Watcher() }

    func updateUIViewController(_ watcher: Watcher, context: Context) {
        watcher.delegate.action = action
        watcher.watch()
    }

    final class Watcher: UIViewController {
        let delegate = ForwardingDelegate()

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            watch()
        }

        func watch() {
            guard viewIfLoaded?.window != nil else { return }
            var sheet: UIViewController = self
            while let parent = sheet.parent {
                sheet = parent
            }
            guard let controller = sheet.presentationController, controller.delegate !== delegate else { return }
            delegate.original = controller.delegate
            controller.delegate = delegate
        }
    }

    final class ForwardingDelegate: NSObject, UIAdaptivePresentationControllerDelegate {
        nonisolated(unsafe) weak var original: (any UIAdaptivePresentationControllerDelegate)?
        var action: () -> Void = {}

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            action()
        }

        nonisolated override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || original?.responds(to: selector) == true
        }

        nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
            original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
        }
    }
}

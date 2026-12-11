import SwiftUI

extension View {
    // MenuBarExtra keeps its window alive between opens, so onAppear fires once and
    // onDisappear never does; the window's visibility follows every open and close.
    func onPopupToggle(_ action: @escaping (_ isOpen: Bool) -> Void) -> some View {
        background(PopupToggleObserver(action: action))
    }
}

private struct PopupToggleObserver: NSViewRepresentable {
    let action: (Bool) -> Void

    func makeNSView(context: Context) -> WindowVisibilityView {
        WindowVisibilityView()
    }

    func updateNSView(_ view: WindowVisibilityView, context: Context) {
        view.action = action
    }
}

private final class WindowVisibilityView: NSView {
    var action: (Bool) -> Void = { _ in }
    private var observation: NSKeyValueObservation?
    private var isOpen = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observation = nil
        guard let window else { return reportVisibility() }
        observation = window.observe(\.isVisible, options: [.initial]) { [weak self] _, _ in
            // Opening flips visibility on, off and on again; read the state once it settles.
            DispatchQueue.main.async { self?.reportVisibility() }
        }
    }

    private func reportVisibility() {
        let isVisible = window?.isVisible == true
        guard isVisible != isOpen else { return }
        isOpen = isVisible
        action(isVisible)
    }
}

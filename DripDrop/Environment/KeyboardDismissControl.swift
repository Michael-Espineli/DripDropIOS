import SwiftUI
import UIKit

struct KeyboardDismissControl: UIViewRepresentable {
    func makeUIView(context: Context) -> WindowAnchor {
        WindowAnchor()
    }

    func updateUIView(_ uiView: WindowAnchor, context: Context) {}

    // Sheets and navigation destinations have their own toolbars. Keep this
    // control in the scene's window so it can follow the keyboard in all of them.
    final class WindowAnchor: UIView {
        private let overlay = KeyboardOverlay()

        init() {
            super.init(frame: .zero)
            let notifications = NotificationCenter.default
            notifications.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
            notifications.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            overlay.removeFromSuperview()
            overlay.isHidden = true
            guard let window else { return }

            window.addSubview(overlay)
            overlay.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                overlay.topAnchor.constraint(equalTo: window.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: window.bottomAnchor),
                overlay.leadingAnchor.constraint(equalTo: window.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: window.trailingAnchor)
            ])
        }

        @objc private func keyboardWillShow(_ notification: Notification) {
            guard let window, window.isKeyWindow,
                  notification.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool != false else { return }
            window.bringSubviewToFront(overlay)
            overlay.isHidden = false
        }

        @objc private func keyboardWillHide(_ notification: Notification) {
            overlay.isHidden = true
        }
    }
}

private final class KeyboardOverlay: UIView {
    private let button = UIButton(type: .system)

    init() {
        super.init(frame: .zero)

        var configuration = UIButton.Configuration.filled()
        configuration.title = "Dismiss Keyboard"
        configuration.image = UIImage(systemName: "keyboard.chevron.compact.down")
        configuration.imagePadding = 8
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = .secondarySystemBackground
        configuration.baseForegroundColor = .label
        configuration.background.strokeColor = .separator
        configuration.background.strokeWidth = 1
        button.configuration = configuration
        button.accessibilityLabel = "Dismiss Keyboard"
        button.addTarget(self, action: #selector(dismissKeyboard), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)

        let keyboard = keyboardLayoutGuide
        keyboard.followsUndockedKeyboard = true
        keyboard.setConstraints([button.bottomAnchor.constraint(equalTo: keyboard.topAnchor, constant: -6)], activeWhenAwayFrom: .top)
        keyboard.setConstraints([button.topAnchor.constraint(equalTo: keyboard.bottomAnchor, constant: 6)], activeWhenNearEdge: .top)

        let trailingKeyboard = button.trailingAnchor.constraint(equalTo: keyboard.trailingAnchor, constant: -8)
        trailingKeyboard.priority = .defaultHigh
        NSLayoutConstraint.activate([
            trailingKeyboard,
            button.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -8),
            button.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 8),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        button.point(inside: convert(point, to: button), with: event)
    }

    @objc private func dismissKeyboard() {
        window?.endEditing(true)
    }
}

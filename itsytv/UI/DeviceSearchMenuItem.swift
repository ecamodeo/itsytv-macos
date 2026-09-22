import AppKit

/// Editable search row displayed at the top of the device list.
///
/// Two things make a text field inside an `NSMenu` awkward, and both are
/// handled here and in `AppController`:
///
///  1. A menu does not hand first responder to a control hosted in an item
///     view, so the field claims it itself once it has a window.
///  2. Rebuilding the menu would destroy the field mid-edit. `AppController`
///     therefore keeps one instance of this view alive and refreshes only the
///     device rows around it while the query changes.
final class DeviceSearchMenuItemView: NSView, NSSearchFieldDelegate {

    /// Called on every edit with the current query.
    var onQueryChange: ((String) -> Void)?

    private let field = NSSearchField()

    var query: String { field.stringValue }

    init(width: CGFloat, height: CGFloat, placeholder: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let fieldHeight: CGFloat = 22
        field.frame = NSRect(
            x: DS.Spacing.sm,
            y: (height - fieldHeight) / 2,
            width: width - (DS.Spacing.sm * 2),
            height: fieldHeight
        )
        field.placeholderString = placeholder
        field.font = DS.Typography.label
        field.focusRingType = .none
        field.delegate = self
        if let cell = field.cell as? NSSearchFieldCell {
            // Report each keystroke rather than waiting for return.
            cell.sendsWholeSearchString = false
            cell.sendsSearchStringImmediately = true
        }
        addSubview(field)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reset() {
        field.stringValue = ""
    }

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // Deferred: the menu window is still assembling its responder chain
        // at the point the view is attached.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            window.makeFirstResponder(self.field)
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        onQueryChange?(field.stringValue)
    }
}

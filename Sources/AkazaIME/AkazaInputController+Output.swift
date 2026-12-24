import Cocoa
import InputMethodKit

extension AkazaInputController {
    func commitText(_ text: String, client: any IMKTextInput) {
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    /// カーソルは末尾に置く。
    func showMarkedText(_ string: NSAttributedString, client: any IMKTextInput) {
        client.setMarkedText(
            string,
            selectionRange: NSRange(location: string.length, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
    }
}

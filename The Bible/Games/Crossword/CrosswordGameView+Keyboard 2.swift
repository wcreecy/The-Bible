import SwiftUI

// A hardware keyboard typing into the board.
extension CrosswordGameView {
    func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        if handleArrowKey(press.key.character) {
            restoreBoardFocus()
            return .handled
        }

        switch press.key {
        case .delete:
            GameKeyboardEcho.shared.press(.delete)
            vm.deleteBackward()
        case .tab:
            vm.moveToEntry(offset: press.modifiers.contains(.shift) ? -1 : 1)
        case .return:
            if press.modifiers.contains(.command) {
                checkPuzzle()
            } else {
                vm.toggleDirection()
            }
        case .space:
            vm.toggleDirection()
        case .escape:
            if selectedPassage != nil {
                selectedPassage = nil
            } else if confirmReveal {
                confirmReveal = false
            } else {
                return .ignored
            }
        default:
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty,
                  let letter = press.characters.first,
                  letter.isLetter else { return .ignored }
            GameKeyboardEcho.shared.pressLetters(in: String(letter))
            vm.type(letter)
        }
        restoreBoardFocus()
        return .handled
    }

    /// Arrow-key characters use the standard function-key scalar values on iPadOS.
    private func handleArrowKey(_ character: Character) -> Bool {
        switch character {
        case "\u{F700}":
            vm.moveSelection(rowDelta: -1, columnDelta: 0)
        case "\u{F701}":
            vm.moveSelection(rowDelta: 1, columnDelta: 0)
        case "\u{F702}":
            vm.moveSelection(rowDelta: 0, columnDelta: -1)
        case "\u{F703}":
            vm.moveSelection(rowDelta: 0, columnDelta: 1)
        default:
            return false
        }
        return true
    }
}

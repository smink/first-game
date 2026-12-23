//
//  SudokuScene.swift
//  first game
//
//  Created by automated assistant on 5/5/26.
//
//  Draws the game and handles input. Rules and saving live in SudokuGame.swift.
//

import SpriteKit

/// Every tappable node, identified by its SKNode name.
nonisolated private enum ButtonID: Equatable {
    // Popup buttons
    case resume, newGame, endPopup, settingsClose, toggleAutoPencil, themeLight, themeDark
    case difficulty(Int)
    // Keypad buttons
    case digit(Int)
    case clear, solve, settings, pencil, copyPaste

    private static let fixed: [ButtonID] = [
        .resume, .newGame, .endPopup, .settingsClose, .toggleAutoPencil, .themeLight, .themeDark,
        .clear, .solve, .settings, .pencil, .copyPaste,
    ]

    var name: String {
        switch self {
        case .resume: "resume"
        case .newGame: "new_game"
        case .endPopup: "end_popup"
        case .settingsClose: "settings_close"
        case .toggleAutoPencil: "toggle_auto_pencil"
        case .themeLight: "theme_light"
        case .themeDark: "theme_dark"
        case .difficulty(let level): "difficulty_\(level)"
        case .digit(let n): "digit_\(n)"
        case .clear: "key_clear"
        case .solve: "key_solve"
        case .settings: "key_settings"
        case .pencil: "key_pencil"
        case .copyPaste: "key_copy_paste"
        }
    }

    init?(name: String) {
        if let match = Self.fixed.first(where: { $0.name == name }) {
            self = match
        } else if name.hasPrefix("difficulty_"), let level = Int(name.dropFirst("difficulty_".count)) {
            self = .difficulty(level)
        } else if name.hasPrefix("digit_"), let n = Int(name.dropFirst("digit_".count)), (1...9).contains(n) {
            self = .digit(n)
        } else {
            return nil
        }
    }

    /// Buttons that live on popups rather than the keypad.
    var isPopupButton: Bool {
        switch self {
        case .resume, .newGame, .endPopup, .settingsClose, .toggleAutoPencil, .themeLight, .themeDark, .difficulty:
            true
        case .digit, .clear, .solve, .settings, .pencil, .copyPaste:
            false
        }
    }
}

class SudokuScene: SKScene {

    private let gridSize = SudokuGame.size
    private var game = SudokuGame.blank

    // Input state
    private var selectedCell: (r: Int, c: Int)?
    private var pencilMode = false
    private var copyMode = false // false = Copy, true = Paste
    private var candidateClipboard: Set<Int>?
    private var longPressTask: Task<Void, Never>?
    private var longPressStart: CGPoint?
    private var gameOver = false

    // Board nodes
    private var boardNode = SKNode()
    private var cellSize: CGFloat = 0
    private var labels = [[SKLabelNode]]()
    private var highlightNodes = [[SKShapeNode]]()
    private var solvedShadeNodes = [[SKShapeNode]]()
    private var candidateNodes = [[[SKLabelNode]]]()
    private var selectionNode: SKShapeNode?
    private var invalidOverlay: SKLabelNode?

    // Keypad nodes
    private var padNode: SKNode?
    private var digitLabels = [Int: SKLabelNode]()
    private var digitBackgrounds = [Int: SKShapeNode]()
    private var pencilLabel: SKLabelNode?
    private var copyPasteLabel: SKLabelNode?

    // Timer
    private var timerLabel: SKLabelNode?
    private var difficultyLabel: SKLabelNode?
    private var timer: Timer?

    // Popups
    private var startupOverlay: SKNode?
    private var difficultyOverlay: SKNode?
    private var generatingOverlay: SKNode?
    private var settingsOverlay: SKNode?
    private var endPopup: SKNode?

    // Settings
    private var autoPencilMarkCompletion = true
    private var isDarkMode = false
    private var isSetUp = false

    private enum SettingsKey {
        static let autoPencil = "autoPencilMarkCompletion"
        static let darkMode = "isDarkMode"
    }

    // MARK: Layout

    /// Vertical space reserved at the bottom for the keypad.
    private let keypadHeight: CGFloat = 140
    /// Vertical space reserved at the top for the timer and difficulty labels.
    private let headerHeight: CGFloat = 135
    private let boardMargin: CGFloat = 20

    /// The square the board occupies, fitted between the header and the keypad.
    private var boardFrame: CGRect {
        let bottom = keypadHeight + boardMargin / 2
        let top = size.height - headerHeight - boardMargin / 2
        let availableHeight = max(0, top - bottom)
        let side = max(0, min(size.width - 2 * boardMargin, availableHeight))
        return CGRect(x: (size.width - side) / 2,
                      y: bottom + (availableHeight - side) / 2,
                      width: side,
                      height: side)
    }

    private var sceneCenter: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }

    /// True while any popup is on screen; taps behind it are ignored.
    private var isModalActive: Bool {
        startupOverlay != nil || difficultyOverlay != nil || generatingOverlay != nil
            || settingsOverlay != nil || endPopup != nil
    }

    // MARK: Theme colors

    private var textColor: SKColor { isDarkMode ? .white : .black }
    private var accentColor: SKColor { isDarkMode ? SKColor(red: 0.45, green: 0.7, blue: 1.0, alpha: 1) : .blue }
    private var userValueColor: SKColor {
        isDarkMode ? SKColor(red: 0.45, green: 0.85, blue: 0.45, alpha: 1) : SKColor(red: 0.0, green: 0.45, blue: 0.0, alpha: 1)
    }
    private var boardFillColor: SKColor { isDarkMode ? SKColor(white: 0.18, alpha: 1) : SKColor(white: 0.95, alpha: 1) }
    /// Background for cells holding a final answer, so they stand apart from cells with a single pencil mark.
    private var solvedCellFillColor: SKColor { isDarkMode ? SKColor(white: 0.32, alpha: 1) : SKColor(white: 0.80, alpha: 1) }
    private var highlightColor: SKColor {
        isDarkMode ? SKColor(red: 0.55, green: 0.45, blue: 0.1, alpha: 0.7) : SKColor(red: 1.0, green: 0.95, blue: 0.5, alpha: 0.6)
    }
    private var keyFillColor: SKColor { isDarkMode ? SKColor(white: 0.3, alpha: 1) : SKColor(white: 0.9, alpha: 1) }
    private var keyDisabledFillColor: SKColor { isDarkMode ? SKColor(white: 0.22, alpha: 1) : SKColor(white: 0.85, alpha: 1) }
    private var keyDisabledTextColor: SKColor { isDarkMode ? SKColor(white: 0.45, alpha: 1) : SKColor(white: 0.6, alpha: 1) }
    private var keyPencilFillColor: SKColor {
        isDarkMode ? SKColor(red: 0.2, green: 0.3, blue: 0.5, alpha: 1) : SKColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 1)
    }

    // MARK: Lifecycle

    override func didMove(to view: SKView) {
        loadSettings()
        backgroundColor = isDarkMode ? .darkGray : .white
        addChild(boardNode)
        isSetUp = true
        relayout()

        // If there's a saved game, prompt the user to resume or start new. Otherwise ask difficulty.
        if SudokuGame.hasSave() {
            showStartupOverlay()
        } else {
            showDifficultyOverlay()
        }
    }

    override func willMove(from view: SKView) {
        super.willMove(from: view)
        stopTimer()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard isSetUp, size.width > 0, size.height > 0 else { return }
        relayout()
    }

    /// Rebuilds every size- or theme-dependent node and re-centers open popups.
    private func relayout() {
        buildBoard()
        buildKeypad()
        setupTimerLabels()
        refreshBoard()
        for overlay in [startupOverlay, difficultyOverlay, generatingOverlay, settingsOverlay, endPopup] {
            overlay?.position = sceneCenter
        }
    }

    private func applyTheme() {
        backgroundColor = isDarkMode ? .darkGray : .white
        relayout()
    }

    // MARK: Board drawing

    private func buildBoard() {
        boardNode.removeAllChildren()
        let frame = boardFrame
        let origin = frame.origin
        let side = frame.width
        let cellSize = side / CGFloat(gridSize)
        self.cellSize = cellSize

        // background square
        let bg = SKShapeNode(rect: frame, cornerRadius: 4)
        bg.fillColor = boardFillColor
        bg.strokeColor = textColor
        bg.lineWidth = 2
        bg.zPosition = -2 // sibling order is ignored, so layer explicitly beneath the cell shading
        boardNode.addChild(bg)

        // grid lines (thicker every third line)
        for i in 0...gridSize {
            let offset = CGFloat(i) * cellSize
            for (start, end) in [
                (CGPoint(x: origin.x + offset, y: origin.y), CGPoint(x: origin.x + offset, y: origin.y + side)),
                (CGPoint(x: origin.x, y: origin.y + offset), CGPoint(x: origin.x + side, y: origin.y + offset)),
            ] {
                let path = CGMutablePath()
                path.move(to: start)
                path.addLine(to: end)
                let line = SKShapeNode(path: path)
                line.strokeColor = textColor
                line.lineWidth = (i % 3 == 0) ? 3 : 1
                boardNode.addChild(line)
            }
        }

        // per-cell highlight, value label, and 3×3 pencil-mark labels
        labels = []
        highlightNodes = []
        solvedShadeNodes = []
        candidateNodes = []
        for r in 0..<gridSize {
            var labelRow = [SKLabelNode]()
            var highlightRow = [SKShapeNode]()
            var shadeRow = [SKShapeNode]()
            var candidateRow = [[SKLabelNode]]()
            for c in 0..<gridSize {
                let center = CGPoint(x: origin.x + CGFloat(c) * cellSize + cellSize / 2,
                                     y: origin.y + CGFloat(gridSize - 1 - r) * cellSize + cellSize / 2)

                // Shading shown behind cells that hold a final answer (given or player-entered).
                let shade = SKShapeNode(rectOf: CGSize(width: cellSize - 2, height: cellSize - 2))
                shade.fillColor = solvedCellFillColor
                shade.strokeColor = .clear
                shade.position = center
                shade.isHidden = true
                shade.zPosition = -1
                boardNode.addChild(shade)
                shadeRow.append(shade)

                let hl = SKShapeNode(rectOf: CGSize(width: cellSize - 6, height: cellSize - 6), cornerRadius: 3)
                hl.fillColor = highlightColor
                hl.strokeColor = .clear
                hl.position = center
                hl.isHidden = true
                hl.zPosition = 0
                boardNode.addChild(hl)
                highlightRow.append(hl)

                let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
                label.fontSize = cellSize * 0.5
                label.verticalAlignmentMode = .center
                label.horizontalAlignmentMode = .center
                label.position = center
                label.zPosition = 1
                boardNode.addChild(label)
                labelRow.append(label)

                // Size and position are set per refresh by layoutCandidates(row:col:).
                var smalls = [SKLabelNode]()
                for _ in 0..<9 {
                    let sLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
                    sLabel.fontColor = textColor
                    sLabel.verticalAlignmentMode = .center
                    sLabel.horizontalAlignmentMode = .center
                    sLabel.zPosition = 0.9
                    boardNode.addChild(sLabel)
                    smalls.append(sLabel)
                }
                candidateRow.append(smalls)
            }
            labels.append(labelRow)
            highlightNodes.append(highlightRow)
            solvedShadeNodes.append(shadeRow)
            candidateNodes.append(candidateRow)
        }

        // selection outline (restored if a cell was already selected before the rebuild)
        let selection = SKShapeNode(rectOf: CGSize(width: cellSize - 4, height: cellSize - 4), cornerRadius: 3)
        selection.strokeColor = accentColor
        selection.lineWidth = 3
        selection.zPosition = 2
        if let s = selectedCell {
            selection.position = labels[s.r][s.c].position
            selection.isHidden = false
        } else {
            selection.isHidden = true
        }
        boardNode.addChild(selection)
        selectionNode = selection
    }

    /// Syncs every board and keypad node with the game state.
    private func refreshBoard() {
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                let value = game.board[r][c]
                labels[r][c].text = value == 0 ? "" : "\(value)"
                labels[r][c].fontColor = game.given[r][c] ? textColor : userValueColor
                solvedShadeNodes[r][c].isHidden = value == 0
                layoutCandidates(row: r, col: c)
            }
        }
        updateHighlights()
        updateKeypad()
    }

    /// Grid shape and font size (as a fraction of the cell) for showing `count` pencil marks.
    /// Fewer marks get a smaller grid and therefore larger digits.
    private func candidateGrid(for count: Int) -> (columns: Int, rows: Int, fontScale: CGFloat, spacingScale: CGFloat) {
        switch count {
        case 0, 1: (1, 1, 0.42, 0)
        case 2: (2, 1, 0.36, 0.38)
        case 3, 4: (2, 2, 0.32, 0.36)
        case 5, 6: (3, 2, 0.27, 0.29)
        default: (3, 3, 0.24, 0.29)
        }
    }

    /// Shows the cell's pencil marks in ascending order, packed into a centered grid sized to the count.
    private func layoutCandidates(row r: Int, col c: Int) {
        let nodes = candidateNodes[r][c]
        // pencil marks are hidden once the cell has a value
        let marks = game.board[r][c] == 0 ? game.candidates[r][c].sorted() : []
        let grid = candidateGrid(for: marks.count)
        let fontSize = cellSize * grid.fontScale
        let spacing = cellSize * grid.spacingScale
        let center = labels[r][c].position

        for (i, node) in nodes.enumerated() {
            guard i < marks.count else {
                node.text = ""
                continue
            }
            let gridRow = i / grid.columns
            let gridCol = i % grid.columns
            // Center a partially filled last row (e.g. 3 marks show as 2 on top, 1 centered below).
            let itemsInRow = min(grid.columns, marks.count - gridRow * grid.columns)
            let dx = (CGFloat(gridCol) - CGFloat(itemsInRow - 1) / 2) * spacing
            let dy = (CGFloat(grid.rows - 1) / 2 - CGFloat(gridRow)) * spacing

            node.text = "\(marks[i])"
            if node.fontSize != fontSize { node.fontSize = fontSize }
            node.position = CGPoint(x: center.x + dx, y: center.y + dy)
        }
    }

    /// Highlights every cell containing, or pencil-marked with, the selected cell's value.
    private func updateHighlights() {
        let value = selectedCell.map { game.board[$0.r][$0.c] } ?? 0
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                highlightNodes[r][c].isHidden = value == 0
                    || !(game.board[r][c] == value || game.candidates[r][c].contains(value))
            }
        }
    }

    private func cellAt(point: CGPoint) -> (r: Int, c: Int)? {
        let frame = boardFrame
        guard frame.width > 0, frame.contains(point) else { return nil }
        let cellSize = frame.width / CGFloat(gridSize)
        let c = Int((point.x - frame.minX) / cellSize)
        let r = gridSize - 1 - Int((point.y - frame.minY) / cellSize)
        guard (0..<gridSize).contains(r), (0..<gridSize).contains(c) else { return nil }
        return (r, c)
    }

    // MARK: Touch handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelLongPress()
        guard !isModalActive, let t = touches.first else { return }
        let loc = t.location(in: self)
        guard let cell = cellAt(point: loc) else { return }
        // schedule long-press to copy or paste pencil marks depending on copyMode
        longPressStart = loc
        longPressTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.handleLongPress(row: cell.r, col: cell.c)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A drag isn't a long-press: cancel once the finger moves away from where it started.
        guard let start = longPressStart, let t = touches.first else { return }
        let loc = t.location(in: self)
        if hypot(loc.x - start.x, loc.y - start.y) > 10 {
            cancelLongPress()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelLongPress()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelLongPress()
        guard let t = touches.first else { return }
        let loc = t.location(in: self)

        let button = atPoint(loc).name.flatMap(ButtonID.init(name:))
        if let button, button.isPopupButton {
            handlePopupButton(button)
            return
        }
        // While a popup is showing, ignore taps on the board and keypad behind it.
        if isModalActive { return }
        if let button {
            handleKeypadButton(button)
            return
        }
        selectCell(at: loc)
    }

    private func cancelLongPress() {
        longPressTask?.cancel()
        longPressTask = nil
        longPressStart = nil
    }

    private func handleLongPress(row r: Int, col c: Int) {
        guard !isModalActive else { return }
        if !copyMode {
            // Copy pencil marks from an open (empty, non-given, not player-filled) cell.
            guard game.isOpenCell(row: r, col: c) else { return }
            candidateClipboard = game.candidates[r][c]
            showToast("Copied", row: r, col: c)
        } else {
            // Paste pencil marks (pencil mode only), replacing the cell's marks.
            guard let clip = candidateClipboard, pencilMode, !game.given[r][c], !game.userFilled[r][c] else { return }
            game.candidates[r][c] = clip
            if autoPencilMarkCompletion { game.promoteSingleCandidates() }
            commitChange()
            showToast("Pasted", row: r, col: c)
        }
    }

    private func showToast(_ text: String, row r: Int, col c: Int) {
        let toast = SKLabelNode(fontNamed: "AvenirNext-Bold")
        toast.text = text
        toast.fontSize = 18
        toast.fontColor = textColor
        toast.position = CGPoint(x: labels[r][c].position.x, y: labels[r][c].position.y + 30)
        toast.zPosition = 40
        addChild(toast)
        toast.run(SKAction.sequence([SKAction.fadeIn(withDuration: 0.05), SKAction.wait(forDuration: 1.0), SKAction.fadeOut(withDuration: 0.2), SKAction.removeFromParent()]))
    }

    private func handlePopupButton(_ button: ButtonID) {
        switch button {
        case .resume:
            removeStartupOverlay()
            if let saved = SudokuGame.loadSave() {
                game = saved
                gameOver = false
                refreshBoard()
                setupTimerLabels()
                startTimer()
            } else {
                // Saved data was unreadable; start fresh instead of leaving an empty board.
                SudokuGame.clearSave()
                showDifficultyOverlay()
            }
        case .newGame:
            removeStartupOverlay()
            showDifficultyOverlay()
        case .endPopup:
            endPopup?.removeFromParent()
            endPopup = nil
            showDifficultyOverlay()
        case .difficulty(let level):
            removeDifficultyOverlay()
            startNewGame(difficulty: level)
        case .settingsClose:
            hideSettingsOverlay()
        case .toggleAutoPencil:
            autoPencilMarkCompletion.toggle()
            saveSettings()
            showSettingsOverlay()
        case .themeLight, .themeDark:
            isDarkMode = (button == .themeDark)
            saveSettings()
            applyTheme()
            showSettingsOverlay()
        case .digit, .clear, .solve, .settings, .pencil, .copyPaste:
            break
        }
    }

    private func handleKeypadButton(_ button: ButtonID) {
        switch button {
        case .digit(let n):
            handleDigit(n)
        case .clear:
            guard let s = selectedCell, !game.given[s.r][s.c] else { return }
            game.clearValue(row: s.r, col: s.c)
            refreshBoard()
            game.save()
        case .solve:
            guard game.hasPuzzle else { return }
            game.revealSolution()
            refreshBoard()
            endGame(message: "Solved")
        case .settings:
            showSettingsOverlay()
        case .pencil:
            togglePencilMode()
        case .copyPaste:
            copyMode.toggle()
            styleModeLabels()
        case .resume, .newGame, .endPopup, .settingsClose, .toggleAutoPencil, .themeLight, .themeDark, .difficulty:
            break
        }
    }

    private func togglePencilMode() {
        pencilMode.toggle()
        styleModeLabels()
        // Turning pencil mode on over a non-player value converts it back into pencil marks.
        if pencilMode, let s = selectedCell, game.isConvertibleToCandidates(row: s.r, col: s.c) {
            game.convertToCandidates(row: s.r, col: s.c)
            refreshBoard()
            game.save()
        }
        updateKeypad()
    }

    private func handleDigit(_ n: Int) {
        guard !game.completedDigits.contains(n), let s = selectedCell, !game.given[s.r][s.c] else { return }

        if pencilMode {
            game.toggleCandidate(n, row: s.r, col: s.c)
            refreshBoard()
            game.save()
        } else if game.place(n, row: s.r, col: s.c) {
            if autoPencilMarkCompletion { game.promoteSingleCandidates() }
            commitChange()
        } else {
            let label = labels[s.r][s.c]
            let original = label.fontColor
            label.fontColor = .red
            label.run(SKAction.sequence([SKAction.wait(forDuration: 0.3), SKAction.run { label.fontColor = original }]))
            showInvalidOverlay(at: label.position)
        }
    }

    private func selectCell(at loc: CGPoint) {
        selectedCell = cellAt(point: loc)
        if let cell = selectedCell {
            selectionNode?.position = labels[cell.r][cell.c].position
            selectionNode?.isHidden = false
            // In pencil mode, a non-player value in the selected cell becomes pencil marks.
            if pencilMode && game.isConvertibleToCandidates(row: cell.r, col: cell.c) {
                game.convertToCandidates(row: cell.r, col: cell.c)
                refreshBoard()
                game.save()
            }
        } else {
            selectionNode?.isHidden = true
        }
        updateHighlights()
        updateKeypad()
    }

    /// Redraws, saves, and checks for a win after a move.
    private func commitChange() {
        refreshBoard()
        game.save()
        if !gameOver && game.isSolved {
            endGame(message: "You win!")
        }
    }

    // MARK: Keypad

    private func buildKeypad() {
        padNode?.removeFromParent()
        digitLabels.removeAll()
        digitBackgrounds.removeAll()

        let pad = SKNode()
        pad.position = CGPoint(x: 0, y: 10)
        addChild(pad)
        padNode = pad

        let w = size.width
        let keySize: CGFloat = min(48, w / 11)
        // three rows: row1 (pencil/settings/copy-paste), row2 (digits), row3 (clear/solve)
        let row1Y: CGFloat = 110
        let row2Y: CGFloat = 70
        let row3Y: CGFloat = 20

        func addTextButton(_ text: String, _ button: ButtonID, x: CGFloat, y: CGFloat, fontSize: CGFloat) -> SKLabelNode {
            let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
            label.fontSize = fontSize
            label.fontColor = textColor
            label.position = CGPoint(x: x, y: y)
            label.text = text
            label.name = button.name
            pad.addChild(label)
            return label
        }

        pencilLabel = addTextButton("", .pencil, x: w * 0.15, y: row1Y, fontSize: 14)
        _ = addTextButton("⚙", .settings, x: w * 0.5, y: row1Y, fontSize: 14)
        copyPasteLabel = addTextButton("", .copyPaste, x: w * 0.85, y: row1Y, fontSize: 14)
        styleModeLabels()

        // Row 2: digit keys centered
        let totalWidth = CGFloat(9) * keySize + CGFloat(8) * 8
        var x = (w - totalWidth) / 2
        for n in 1...9 {
            let bg = SKShapeNode(circleOfRadius: keySize / 1.6)
            bg.fillColor = keyFillColor
            bg.strokeColor = textColor
            bg.lineWidth = 1
            bg.position = CGPoint(x: x + keySize / 2, y: row2Y)
            bg.name = ButtonID.digit(n).name
            pad.addChild(bg)

            let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
            label.fontSize = keySize * 0.6
            label.fontColor = textColor
            label.position = CGPoint(x: x + keySize / 2, y: row2Y - 2)
            label.name = ButtonID.digit(n).name
            label.zPosition = 1
            label.text = "\(n)"
            pad.addChild(label)

            digitLabels[n] = label
            digitBackgrounds[n] = bg
            x += keySize + 8
        }

        _ = addTextButton("Clear", .clear, x: w * 0.33, y: row3Y, fontSize: 16)
        _ = addTextButton("Solve", .solve, x: w * 0.66, y: row3Y, fontSize: 16)
    }

    /// Updates the Pencil and Copy/Paste toggle labels to match the current modes.
    private func styleModeLabels() {
        pencilLabel?.text = pencilMode ? "Pencil:On" : "Pencil:Off"
        pencilLabel?.fontColor = pencilMode ? accentColor : textColor
        copyPasteLabel?.text = copyMode ? "Paste" : "Copy"
        copyPasteLabel?.fontColor = copyMode ? accentColor : textColor
    }

    /// Styles digit keys: grayed out when complete, highlighted when pencil-marked in the selected cell.
    private func updateKeypad() {
        let completed = game.completedDigits
        let penciled: Set<Int> = (pencilMode ? selectedCell.map { game.candidates[$0.r][$0.c] } : nil) ?? []
        for n in 1...9 {
            guard let label = digitLabels[n], let bg = digitBackgrounds[n] else { continue }
            if completed.contains(n) {
                label.fontColor = keyDisabledTextColor
                bg.fillColor = keyDisabledFillColor
                bg.alpha = 0.7
            } else if penciled.contains(n) {
                label.fontColor = accentColor
                bg.fillColor = keyPencilFillColor
                bg.alpha = 1.0
            } else {
                label.fontColor = textColor
                bg.fillColor = keyFillColor
                bg.alpha = 1.0
            }
        }
    }

    private func showInvalidOverlay(at pos: CGPoint) {
        invalidOverlay?.removeFromParent()
        let overlay = SKLabelNode(fontNamed: "AvenirNext-Bold")
        overlay.text = "✕"
        overlay.fontSize = 40
        overlay.fontColor = .red
        // Center the ✕ on the cell rather than sitting it on its text baseline.
        overlay.verticalAlignmentMode = .center
        overlay.horizontalAlignmentMode = .center
        overlay.position = pos
        overlay.zPosition = 10
        addChild(overlay)
        invalidOverlay = overlay
        overlay.run(SKAction.sequence([SKAction.scale(to: 1.2, duration: 0.08), SKAction.wait(forDuration: 1.4), SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
    }

    // MARK: Game flow

    private func startNewGame(difficulty: Int) {
        stopTimer()
        showGeneratingOverlay()
        let removals: Int
        switch difficulty {
        case 1: removals = 30
        case 2: removals = 45
        default: removals = 55
        }
        Task {
            // Generation can be slow, so run it off the main actor; the scene is updated back here.
            let puzzle = await Task.detached(priority: .userInitiated) {
                SudokuSolver.generate(removals: removals)
            }.value

            game = SudokuGame(puzzle: puzzle, difficulty: difficulty)
            gameOver = false
            refreshBoard()
            game.save()
            hideGeneratingOverlay()
            setupTimerLabels()
            startTimer()
        }
    }

    private func endGame(message: String) {
        gameOver = true
        stopTimer()
        SudokuGame.clearSave()

        let popup = SKNode()
        let bg = makeOverlayBackground(width: size.width * 0.8, height: 120, fill: SKColor(white: 0.1, alpha: 0.9))
        bg.name = ButtonID.endPopup.name
        popup.addChild(bg)
        let label = makeOverlayLabel(message, fontSize: 36, at: .zero, button: .endPopup)
        label.verticalAlignmentMode = .center
        popup.addChild(label)
        popup.zPosition = 50
        popup.position = sceneCenter
        popup.name = ButtonID.endPopup.name
        addChild(popup)
        endPopup = popup
        popup.setScale(0.5)
        popup.run(SKAction.sequence([SKAction.scale(to: 1.05, duration: 0.18), SKAction.scale(to: 1.0, duration: 0.08)]))
    }

    // MARK: Settings

    private func loadSettings() {
        let defaults = UserDefaults.standard
        // Without registered defaults, bool(forKey:) returns false for settings never saved.
        defaults.register(defaults: [SettingsKey.autoPencil: true, SettingsKey.darkMode: false])
        autoPencilMarkCompletion = defaults.bool(forKey: SettingsKey.autoPencil)
        isDarkMode = defaults.bool(forKey: SettingsKey.darkMode)
    }

    private func saveSettings() {
        let defaults = UserDefaults.standard
        defaults.set(autoPencilMarkCompletion, forKey: SettingsKey.autoPencil)
        defaults.set(isDarkMode, forKey: SettingsKey.darkMode)
    }

    // MARK: Popups
    // Each popup is built around (0, 0) and positioned at the scene center, so relayout() can re-center it.

    private func makeOverlayBackground(width: CGFloat, height: CGFloat, fill: SKColor) -> SKShapeNode {
        let bg = SKShapeNode(rectOf: CGSize(width: width, height: height), cornerRadius: 12)
        bg.fillColor = fill
        bg.strokeColor = .clear
        return bg
    }

    private func makeOverlayLabel(_ text: String, fontSize: CGFloat, at position: CGPoint, button: ButtonID? = nil) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = .white
        label.position = position
        label.name = button?.name
        return label
    }

    private func presentOverlay(_ overlay: SKNode, zPosition: CGFloat) {
        overlay.zPosition = zPosition
        overlay.position = sceneCenter
        addChild(overlay)
    }

    private func showStartupOverlay() {
        startupOverlay?.removeFromParent()
        let overlay = SKNode()
        overlay.addChild(makeOverlayBackground(width: size.width * 0.9, height: 160, fill: SKColor(white: 0.0, alpha: 0.7)))
        overlay.addChild(makeOverlayLabel("Resume saved game?", fontSize: 22, at: CGPoint(x: 0, y: 30)))
        overlay.addChild(makeOverlayLabel("Resume", fontSize: 18, at: CGPoint(x: -60, y: -25), button: .resume))
        overlay.addChild(makeOverlayLabel("New Game", fontSize: 18, at: CGPoint(x: 60, y: -25), button: .newGame))
        presentOverlay(overlay, zPosition: 60)
        startupOverlay = overlay
    }

    private func removeStartupOverlay() {
        startupOverlay?.removeFromParent()
        startupOverlay = nil
    }

    private func showDifficultyOverlay() {
        difficultyOverlay?.removeFromParent()
        let overlay = SKNode()
        overlay.addChild(makeOverlayBackground(width: size.width * 0.9, height: 220, fill: SKColor(white: 0.0, alpha: 0.7)))
        overlay.addChild(makeOverlayLabel("Pick difficulty", fontSize: 22, at: CGPoint(x: 0, y: 40)))
        overlay.addChild(makeOverlayLabel("1 - Easy", fontSize: 18, at: CGPoint(x: 0, y: 8), button: .difficulty(1)))
        overlay.addChild(makeOverlayLabel("2 - Medium", fontSize: 18, at: CGPoint(x: 0, y: -22), button: .difficulty(2)))
        overlay.addChild(makeOverlayLabel("3 - Hard", fontSize: 18, at: CGPoint(x: 0, y: -52), button: .difficulty(3)))
        presentOverlay(overlay, zPosition: 60)
        difficultyOverlay = overlay
    }

    private func removeDifficultyOverlay() {
        difficultyOverlay?.removeFromParent()
        difficultyOverlay = nil
    }

    private func showGeneratingOverlay() {
        generatingOverlay?.removeFromParent()
        let overlay = SKNode()
        overlay.addChild(makeOverlayBackground(width: size.width * 0.7, height: 80, fill: SKColor(white: 0.0, alpha: 0.7)))
        let label = makeOverlayLabel("Generating board...", fontSize: 22, at: .zero)
        label.verticalAlignmentMode = .center
        overlay.addChild(label)
        presentOverlay(overlay, zPosition: 100)
        generatingOverlay = overlay
    }

    private func hideGeneratingOverlay() {
        generatingOverlay?.removeFromParent()
        generatingOverlay = nil
    }

    private func showSettingsOverlay() {
        settingsOverlay?.removeFromParent()
        let overlay = SKNode()
        let fill = isDarkMode ? SKColor(white: 0.2, alpha: 0.95) : SKColor(white: 0.0, alpha: 0.7)
        overlay.addChild(makeOverlayBackground(width: size.width * 0.85, height: 280, fill: fill))
        overlay.addChild(makeOverlayLabel("Settings", fontSize: 24, at: CGPoint(x: 0, y: 110)))

        // Pencil mark auto-complete toggle
        let autoLabel = makeOverlayLabel("Pencil Mark Auto-Complete:", fontSize: 16, at: CGPoint(x: -150, y: 50))
        autoLabel.horizontalAlignmentMode = .left
        overlay.addChild(autoLabel)

        let autoToggle = makeOverlayLabel(autoPencilMarkCompletion ? "ON" : "OFF", fontSize: 16,
                                          at: CGPoint(x: 130, y: 50), button: .toggleAutoPencil)
        autoToggle.fontColor = autoPencilMarkCompletion ? .green : .red
        overlay.addChild(autoToggle)

        // Theme toggle
        let themeLabel = makeOverlayLabel("Theme:", fontSize: 16, at: CGPoint(x: -150, y: -20))
        themeLabel.horizontalAlignmentMode = .left
        overlay.addChild(themeLabel)

        let lightBtn = makeOverlayLabel("Light", fontSize: 14, at: CGPoint(x: -30, y: -20), button: .themeLight)
        lightBtn.fontColor = !isDarkMode ? accentColor : .white
        overlay.addChild(lightBtn)

        let darkBtn = makeOverlayLabel("Dark", fontSize: 14, at: CGPoint(x: 50, y: -20), button: .themeDark)
        darkBtn.fontColor = isDarkMode ? accentColor : .white
        overlay.addChild(darkBtn)

        overlay.addChild(makeOverlayLabel("Close", fontSize: 18, at: CGPoint(x: 0, y: -90), button: .settingsClose))

        presentOverlay(overlay, zPosition: 70)
        settingsOverlay = overlay
    }

    private func hideSettingsOverlay() {
        settingsOverlay?.removeFromParent()
        settingsOverlay = nil
    }

    // MARK: Timer

    /// Creates the timer and difficulty labels at the top, below the Dynamic Island.
    private func setupTimerLabels() {
        timerLabel?.removeFromParent()
        difficultyLabel?.removeFromParent()

        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.fontSize = 24
        label.fontColor = textColor
        label.position = CGPoint(x: size.width / 2, y: size.height - 90)
        label.zPosition = 999
        addChild(label)
        timerLabel = label
        updateTimerLabel()

        let diffLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        diffLabel.fontSize = 20
        diffLabel.fontColor = textColor
        diffLabel.position = CGPoint(x: size.width / 2, y: size.height - 120)
        diffLabel.zPosition = 999
        let names = [1: "Easy", 2: "Medium", 3: "Hard"]
        diffLabel.text = names[game.difficulty].map { "Difficulty: \($0)" } ?? ""
        addChild(diffLabel)
        difficultyLabel = diffLabel
    }

    /// Starts the clock from the game's current elapsed time.
    private func startTimer() {
        timer?.invalidate()
        updateTimerLabel()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.timerTick()
            }
        }
    }

    private func timerTick() {
        game.elapsedSeconds += 1
        updateTimerLabel()
        // Save so a resumed game continues from the same time.
        if !gameOver { game.save() }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func updateTimerLabel() {
        timerLabel?.text = String(format: "Time: %02d:%02d", game.elapsedSeconds / 60, game.elapsedSeconds % 60)
    }
}

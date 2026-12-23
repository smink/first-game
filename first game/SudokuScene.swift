//
//  SudokuScene.swift
//  first game
//
//  Created by automated assistant on 5/5/26.
//

import SpriteKit

class SudokuScene: SKScene {

    let gridSize = 9
    var board = [[Int]]()
    var given = [[Bool]]()
    var userFilled = [[Bool]]() // Track cells filled by user
    var labels = [[SKLabelNode?]]()
    var selectedCell: (r: Int, c: Int)?
    var highlightNodes = [[SKShapeNode?]]()
    var keypadLabels = [Int: SKLabelNode]()
    var keypadBGs = [Int: SKShapeNode]()
    private var invalidOverlay: SKLabelNode?
    private var winPopup: SKNode?
    private var gameWon = false
    // pencil marks (candidates)
    var candidates = [[Set<Int>]]()
    var candidateNodes = [[[SKLabelNode]]]()
    var pencilMode = false
    var candidateClipboard: Set<Int>? = nil
    private var longPressWorkItem: DispatchWorkItem?
    var copyMode = false // false = Copy, true = Paste
    var copyPasteLabel: SKLabelNode?
    var disabledNumbers = Set<Int>()

    // visual nodes
    private var boardNode = SKNode()
    private var selectionNode: SKShapeNode?

    // Gameplay timer
    private var timerLabel: SKLabelNode?
    private var difficultyLabel: SKLabelNode?
    private var timer: Timer?
    private var elapsedSeconds: Int = 0
    private var currentDifficulty: Int = 0
    // Board generation overlay
    private var generatingOverlay: SKNode?
    // Settings
    private var settingsOverlay: SKNode?
    private var autoPencilMarkCompletion = true
    private var isDarkMode = false

    override func didMove(to view: SKView) {
        // Load settings first
        loadSettings()
        
        backgroundColor = isDarkMode ? .darkGray : .white

        // initialize arrays
        board = Array(repeating: Array(repeating: 0, count: gridSize), count: gridSize)
        given = Array(repeating: Array(repeating: false, count: gridSize), count: gridSize)
        userFilled = Array(repeating: Array(repeating: false, count: gridSize), count: gridSize)
        labels = Array(repeating: Array(repeating: nil, count: gridSize), count: gridSize)
        highlightNodes = Array(repeating: Array(repeating: nil, count: gridSize), count: gridSize)
        candidates = Array(repeating: Array(repeating: Set<Int>(), count: gridSize), count: gridSize)
        candidateNodes = Array(repeating: Array(repeating: [SKLabelNode](), count: gridSize), count: gridSize)

        addChild(boardNode)

        buildVisualBoard()
        buildKeypad()
        setupTimerLabel()

        // If there's a saved game, prompt the user to resume or start new. Otherwise ask difficulty and start a new puzzle.
        if hasSavedGame() {
            showStartupOverlay()
        } else {
            showDifficultyOverlay()
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        let loc = t.location(in: self)
        // schedule long-press to copy or paste candidates depending on copyMode
        if let cell = cellAt(point: loc) {
            let r = cell.r
            let c = cell.c
            longPressWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                if !self.copyMode {
                    // Copy mode: copy candidates from this cell (only if eligible for pencil marks)
                    // Eligible cells: empty cells that are not given and not user-filled
                    if self.board[r][c] == 0 && !self.given[r][c] && !self.userFilled[r][c] {
                        self.candidateClipboard = self.candidates[r][c]
                        // show copied overlay
                        let copyLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
                        copyLabel.text = "Copied"
                        copyLabel.fontSize = 18
                        copyLabel.fontColor = .black
                        if let lbl = self.labels[r][c] {
                            copyLabel.position = CGPoint(x: lbl.position.x, y: lbl.position.y + 30)
                        } else {
                            copyLabel.position = loc
                        }
                        copyLabel.zPosition = 40
                        self.addChild(copyLabel)
                        copyLabel.run(SKAction.sequence([SKAction.fadeIn(withDuration: 0.05), SKAction.wait(forDuration: 1.0), SKAction.fadeOut(withDuration: 0.2), SKAction.removeFromParent()]))
                    }
                } else {
                    // Paste mode: paste clipboard into this cell (if allowed)
                    if let clip = self.candidateClipboard, self.pencilMode, !self.given[r][c], !self.userFilled[r][c] {
                        self.candidates[r][c] = clip
                        // refresh full board visuals so main label and small candidates are in sync
                        self.drawNumbers()
                        // auto-promote any singletons created
                        self.autoPromoteSingles()
                        self.saveGame()
                        // show pasted overlay
                        let pasteLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
                        pasteLabel.text = "Pasted"
                        pasteLabel.fontSize = 18
                        pasteLabel.fontColor = .black
                        if let lbl = self.labels[r][c] {
                            pasteLabel.position = CGPoint(x: lbl.position.x, y: lbl.position.y + 30)
                        } else {
                            pasteLabel.position = loc
                        }
                        pasteLabel.zPosition = 40
                        self.addChild(pasteLabel)
                        pasteLabel.run(SKAction.sequence([SKAction.fadeIn(withDuration: 0.05), SKAction.wait(forDuration: 1.0), SKAction.fadeOut(withDuration: 0.2), SKAction.removeFromParent()]))
                    }
                }
            }
            longPressWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
        }
    }

    func buildVisualBoard() {
        boardNode.removeAllChildren()
        let margin: CGFloat = 20
        let size = min(self.size.width, self.size.height) - 2 * margin
        let origin = CGPoint(x: (self.size.width - size) / 2, y: (self.size.height - size) / 2 + 40)
        let cellSize = size / CGFloat(gridSize)

        // background square
        let bg = SKShapeNode(rect: CGRect(x: origin.x, y: origin.y, width: size, height: size), cornerRadius: 4)
        bg.fillColor = SKColor(white: 0.95, alpha: 1)
        bg.strokeColor = .black
        bg.lineWidth = 2
        boardNode.addChild(bg)

        // grid lines
        for i in 0...gridSize {
            let x = origin.x + CGFloat(i) * cellSize
            let pathV = CGMutablePath()
            pathV.move(to: CGPoint(x: x, y: origin.y))
            pathV.addLine(to: CGPoint(x: x, y: origin.y + size))
            let lineV = SKShapeNode(path: pathV)
            lineV.strokeColor = .black
            lineV.lineWidth = (i % 3 == 0) ? 3 : 1
            boardNode.addChild(lineV)

            let y = origin.y + CGFloat(i) * cellSize
            let pathH = CGMutablePath()
            pathH.move(to: CGPoint(x: origin.x, y: y))
            pathH.addLine(to: CGPoint(x: origin.x + size, y: y))
            let lineH = SKShapeNode(path: pathH)
            lineH.strokeColor = .black
            lineH.lineWidth = (i % 3 == 0) ? 3 : 1
            boardNode.addChild(lineH)
        }

        // labels and highlight backgrounds
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                let x = origin.x + CGFloat(c) * cellSize + cellSize/2
                let y = origin.y + CGFloat(gridSize - 1 - r) * cellSize + cellSize/2
                // highlight background (behind label)
                let hl = SKShapeNode(rectOf: CGSize(width: cellSize - 6, height: cellSize - 6), cornerRadius: 3)
                hl.fillColor = SKColor(red: 1.0, green: 0.95, blue: 0.5, alpha: 0.6)
                hl.strokeColor = .clear
                hl.position = CGPoint(x: x, y: y)
                hl.isHidden = true
                hl.zPosition = 0
                boardNode.addChild(hl)
                highlightNodes[r][c] = hl

                let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
                label.fontSize = cellSize * 0.5
                label.fontColor = .black
                label.verticalAlignmentMode = .center
                label.horizontalAlignmentMode = .center
                label.position = CGPoint(x: x, y: y)
                label.zPosition = 1
                boardNode.addChild(label)
                labels[r][c] = label

                // candidate small labels (3x3)
                var smalls = [SKLabelNode]()
                let smallFont = cellSize * 0.20
                let offset = cellSize * 0.28
                for i in 0..<9 {
                    let sr = i / 3
                    let sc = i % 3
                    let dx = CGFloat(sc - 1) * offset / 1.1
                    let dy = CGFloat(1 - sr) * offset / 1.1
                    let sLabel = SKLabelNode(fontNamed: "AvenirNext-Regular")
                    sLabel.fontSize = smallFont
                    sLabel.fontColor = .black
                    sLabel.verticalAlignmentMode = .center
                    sLabel.horizontalAlignmentMode = .center
                    sLabel.position = CGPoint(x: x + dx, y: y + dy)
                    sLabel.zPosition = 0.9
                    sLabel.text = ""
                    boardNode.addChild(sLabel)
                    smalls.append(sLabel)
                }
                candidateNodes[r][c] = smalls
            }
        }

        // selection node
        selectionNode = SKShapeNode(rectOf: CGSize(width: cellSize - 4, height: cellSize - 4), cornerRadius: 3)
        selectionNode?.strokeColor = .blue
        selectionNode?.lineWidth = 3
        selectionNode?.isHidden = true
        selectionNode?.zPosition = 2
        boardNode.addChild(selectionNode!)
    }

    func drawNumbers() {
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                let val = board[r][c]
                if let lbl = labels[r][c] {
                    lbl.text = val == 0 ? "" : "\(val)"
                    lbl.fontColor = given[r][c] ? .black : SKColor(red: 0.0, green: 0.45, blue: 0.0, alpha: 1)
                }
                // update candidate display
                updateCandidateDisplay(row: r, col: c)
            }
        }
        // keep highlights in sync with selection
        if let s = selectedCell {
            let val = board[s.r][s.c]
            updateHighlights(for: val == 0 ? nil : val)
        } else {
            updateHighlights(for: nil)
        }
        // update keypad visuals if in pencil mode or after changes
        updateKeypadForPencilSelection()
    }

    func updateCandidateDisplay(row: Int, col: Int) {
        // hide candidates if final value present
        let val = board[row][col]
        let nodes = candidateNodes[row][col]
        // always keep the main (large) label in sync
        if let main = labels[row][col] {
            main.text = val == 0 ? "" : "\(val)"
        }
        if val != 0 {
            for node in nodes { node.text = "" }
            return
        }
        let set = candidates[row][col]
        for i in 0..<9 {
            let d = i + 1
            if set.contains(d) {
                nodes[i].text = "\(d)"
            } else {
                nodes[i].text = ""
            }
        }
    }

    func cellAt(point: CGPoint) -> (r: Int, c: Int)? {
        let margin: CGFloat = 20
        let size = min(self.size.width, self.size.height) - 2 * margin
        let origin = CGPoint(x: (self.size.width - size) / 2, y: (self.size.height - size) / 2 + 40)
        let cellSize = size / CGFloat(gridSize)

        if point.x < origin.x || point.x > origin.x + size || point.y < origin.y || point.y > origin.y + size { return nil }
        let c = Int((point.x - origin.x) / cellSize)
        let r = gridSize - 1 - Int((point.y - origin.y) / cellSize)
        if r >= 0 && r < gridSize && c >= 0 && c < gridSize {
            return (r, c)
        }
        return nil
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // cancel any pending long-press
        longPressWorkItem?.cancel()
        longPressWorkItem = nil

        guard let t = touches.first else { return }
        let loc = t.location(in: self)

        // Resolve frontmost node at touch
        let node = atPoint(loc)
        if let name = node.name {
            // Startup overlay buttons
            if name == "resume_btn" {
                if loadGame() {
                    drawNumbers()
                    updateKeypadAvailability()
                    startTimer()
                }
                removeStartupOverlay()
                return
            }
            if name == "new_btn" {
                removeStartupOverlay()
                showDifficultyOverlay()
                return
            }

            // Win popup tapped -> prompt for difficulty for a new game
            if name == "win_popup" {
                winPopup?.removeFromParent()
                winPopup = nil
                gameWon = false
                showDifficultyOverlay()
                return
            }

            // keypad and buttons
            if name.hasPrefix("key_") {
                let part = String(name.dropFirst(4))
                if part == "clear" {
                    if let s = selectedCell {
                        if !given[s.r][s.c] {
                            board[s.r][s.c] = 0
                            drawNumbers()
                            updateKeypadAvailability()
                            saveGame()
                        }
                    }
                } else if part == "solve" {
                    // reveal solution
                    if solve(&board) {
                        drawNumbers()
                        updateKeypadAvailability()
                        saveGame()
                        checkWin()
                    }
                } else if part == "settings" {
                    showSettingsOverlay()
                } else if part == "pencil" {
                    // toggle pencil mode
                    pencilMode.toggle()
                    if let p = keypadLabels[0] {
                        p.text = pencilMode ? "Pencil:On" : "Pencil:Off"
                        p.fontColor = pencilMode ? .blue : (isDarkMode ? .white : .black)
                    }
                    // if we just turned pencil mode on and a non-given final is selected, convert it to candidates
                    if pencilMode, let s = selectedCell, board[s.r][s.c] != 0 && !given[s.r][s.c] && !userFilled[s.r][s.c] {
                        // clear the final value and initialize candidate set for this cell
                        board[s.r][s.c] = 0
                        var set = Set<Int>()
                        for d in 1...9 {
                            if isValid(d, row: s.r, col: s.c, in: board) {
                                set.insert(d)
                            }
                        }
                        candidates[s.r][s.c] = set
                        updateCandidateDisplay(row: s.r, col: s.c)
                        drawNumbers()
                        saveGame()
                    }
                    updateKeypadForPencilSelection()
                } else if part == "copy" {
                    // toggle copy/paste mode
                    copyMode.toggle()
                    if let lbl = copyPasteLabel {
                        lbl.text = copyMode ? "Paste" : "Copy"
                        lbl.fontColor = copyMode ? .blue : (isDarkMode ? .white : .black)
                    }
                } else if let n = Int(part) {
                    // if number fully placed, ignore taps
                    if disabledNumbers.contains(n) { return }
                    guard let s = selectedCell else { return }
                    // do not allow edits to given cells
                    if given[s.r][s.c] { return }
                    if pencilMode {
                        // toggle candidate in pencil mode
                        if candidates[s.r][s.c].contains(n) {
                            candidates[s.r][s.c].remove(n)
                        } else {
                            candidates[s.r][s.c].insert(n)
                        }
                        // refresh visuals
                        drawNumbers()
                        updateKeypadForPencilSelection()
                        saveGame()
                    } else {
                        // immediate final placement
                        if isValid(n, row: s.r, col: s.c, in: board) {
                            // ensure move keeps puzzle solvable
                            var copy = board
                            copy[s.r][s.c] = n
                            if fillBoard(&copy) {
                                board[s.r][s.c] = n
                                userFilled[s.r][s.c] = true // Mark as user-filled
                                // auto-eliminate candidates
                                eliminateDigit(n, atRow: s.r, col: s.c)
                                drawNumbers()
                                updateKeypadAvailability()
                                saveGame()
                                checkWin()
                            } else {
                                if let lbl = labels[s.r][s.c] {
                                    let orig = lbl.fontColor
                                    lbl.fontColor = .red
                                    lbl.run(SKAction.sequence([SKAction.wait(forDuration: 0.3), SKAction.run { lbl.fontColor = orig }]))
                                    showInvalidOverlay(at: lbl.position)
                                }
                            }
                        } else {
                            if let lbl = labels[s.r][s.c] {
                                let orig = lbl.fontColor
                                lbl.fontColor = .red
                                lbl.run(SKAction.sequence([SKAction.wait(forDuration: 0.3), SKAction.run { lbl.fontColor = orig }]))
                                showInvalidOverlay(at: lbl.position)
                            }
                        }
                    }
                }
                return
            }
            // difficulty buttons
            if name.hasPrefix("diff_") {
                if let level = Int(name.split(separator: "_")[1]) {
                    removeDifficultyOverlay()
                    startNewGame(difficulty: level)
                }
                return
            }

            // Settings overlay buttons
            if name == "settings_close" {
                hideSettingsOverlay()
                return
            }
            if name == "toggle_pencil" {
                autoPencilMarkCompletion.toggle()
                saveSettings()
                hideSettingsOverlay()
                showSettingsOverlay()
                return
            }
            if name == "theme_light" {
                isDarkMode = false
                saveSettings()
                backgroundColor = .white
                buildVisualBoard()
                drawNumbers()
                let lightColor = SKColor.black
                timerLabel?.fontColor = lightColor
                difficultyLabel?.fontColor = lightColor
                hideSettingsOverlay()
                showSettingsOverlay()
                return
            }
            if name == "theme_dark" {
                isDarkMode = true
                saveSettings()
                backgroundColor = .darkGray
                buildVisualBoard()
                drawNumbers()
                let darkColor = SKColor.white
                timerLabel?.fontColor = darkColor
                difficultyLabel?.fontColor = darkColor
                hideSettingsOverlay()
                showSettingsOverlay()
                return
            }
        }

        // board selection
        if let cell = cellAt(point: loc) {
            selectedCell = cell
            if let lbl = labels[cell.r][cell.c] {
                selectionNode?.position = lbl.position
                selectionNode?.isHidden = false
            }
            // If we're in pencil mode and the selected cell currently has a non-given final value,
            // convert it to pencil mode by clearing the final value and initializing candidates for that cell.
            if pencilMode && board[cell.r][cell.c] != 0 && !given[cell.r][cell.c] && !userFilled[cell.r][cell.c] {
                // clear the final value and initialize candidate set for this cell
                board[cell.r][cell.c] = 0
                var s = Set<Int>()
                for d in 1...9 {
                    if isValid(d, row: cell.r, col: cell.c, in: board) {
                        s.insert(d)
                    }
                }
                candidates[cell.r][cell.c] = s
                updateCandidateDisplay(row: cell.r, col: cell.c)
                drawNumbers()
                saveGame()
            }
            let val = board[cell.r][cell.c]
            updateHighlights(for: val == 0 ? nil : val)
            updateKeypadForPencilSelection()
        } else {
            selectedCell = nil
            selectionNode?.isHidden = true
            updateHighlights(for: nil)
            updateKeypadForPencilSelection()
        }
    }

    func updateHighlights(for value: Int?) {
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                if let hl = highlightNodes[r][c] {
                    if let v = value, v != 0 {
                        // highlight if the final number matches OR if penciled candidate contains it
                        if board[r][c] == v || candidates[r][c].contains(v) {
                            hl.isHidden = false
                        } else {
                            hl.isHidden = true
                        }
                    } else {
                        hl.isHidden = true
                    }
                }
            }
        }
    }

    func buildKeypad() {
        // simple numeric keypad at bottom
        let padNode = SKNode()
        padNode.position = CGPoint(x: 0, y: 10)
        addChild(padNode)

        let w = self.size.width
        let keySize: CGFloat = min(48, w / 11)
        // three rows: row1 (pencil/copy-paste), row2 (numbers), row3 (clear/solve)
        let row1Y: CGFloat = 110
        let row2Y: CGFloat = 70
        let row3Y: CGFloat = 20

        // Row 1: Pencil toggle (left), Settings (middle), Paste (right)
        let pencil = SKLabelNode(fontNamed: "AvenirNext-Bold")
        pencil.fontSize = 14
        pencil.fontColor = isDarkMode ? .white : .black
        pencil.position = CGPoint(x: w * 0.15, y: row1Y)
        pencil.text = "Pencil:Off"
        pencil.name = "key_pencil"
        padNode.addChild(pencil)
        keypadLabels[0] = pencil

        let settings = SKLabelNode(fontNamed: "AvenirNext-Bold")
        settings.fontSize = 14
        settings.fontColor = isDarkMode ? .white : .black
        settings.position = CGPoint(x: w * 0.5, y: row1Y)
        settings.text = "⚙"
        settings.name = "key_settings"
        padNode.addChild(settings)

        let copyPaste = SKLabelNode(fontNamed: "AvenirNext-Bold")
        copyPaste.fontSize = 14
        copyPaste.fontColor = isDarkMode ? .white : .black
        copyPaste.position = CGPoint(x: w * 0.85, y: row1Y)
        copyPaste.text = "Copy"
        copyPaste.name = "key_copy"
        padNode.addChild(copyPaste)
        copyPasteLabel = copyPaste

        // Row 2: number keys centered
        let totalWidth = CGFloat(9) * keySize + CGFloat(8) * 8
        let startX = (w - totalWidth) / 2
        var x = startX
        for i in 1...9 {
            let bg = SKShapeNode(circleOfRadius: keySize/1.6)
            bg.fillColor = isDarkMode ? SKColor(white: 0.3, alpha: 1) : SKColor(white: 0.9, alpha: 1)
            bg.strokeColor = isDarkMode ? .white : .black
            bg.lineWidth = 1
            bg.position = CGPoint(x: x + keySize/2, y: row2Y)
            bg.name = "key_\(i)"
            padNode.addChild(bg)

            let lbl = SKLabelNode(fontNamed: "AvenirNext-Bold")
            lbl.fontSize = keySize * 0.6
            lbl.fontColor = isDarkMode ? .white : .black
            lbl.position = CGPoint(x: x + keySize/2, y: row2Y - 2)
            lbl.name = "key_\(i)"
            lbl.zPosition = 1
            lbl.text = "\(i)"
            padNode.addChild(lbl)

            // store references for enabling/disabling
            keypadLabels[i] = lbl
            keypadBGs[i] = bg

            x += keySize + 8
        }

        // Row 3: Clear and Solve
        let clear = SKLabelNode(fontNamed: "AvenirNext-Bold")
        clear.fontSize = 16
        clear.fontColor = isDarkMode ? .white : .black
        clear.position = CGPoint(x: w * 0.33, y: row3Y)
        clear.text = "Clear"
        clear.name = "key_clear"
        padNode.addChild(clear)

        let solve = SKLabelNode(fontNamed: "AvenirNext-Bold")
        solve.fontSize = 16
        solve.fontColor = isDarkMode ? .white : .black
        solve.position = CGPoint(x: w * 0.66, y: row3Y)
        solve.text = "Solve"
        solve.name = "key_solve"
        padNode.addChild(solve)
    }

    func updateKeypadAvailability() {
        // count occurrences of each number
        var counts = Array(repeating: 0, count: 10)
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                let v = board[r][c]
                if v >= 1 && v <= 9 { counts[v] += 1 }
            }
        }
        disabledNumbers.removeAll()
        for n in 1...9 {
            let done = (counts[n] >= 9)
            if done {
                disabledNumbers.insert(n)
            }
            if let lbl = keypadLabels[n], let bg = keypadBGs[n] {
                if done {
                    // gray out but keep visible
                    lbl.fontColor = SKColor(white: 0.6, alpha: 1)
                    bg.fillColor = SKColor(white: 0.85, alpha: 1)
                    bg.alpha = 0.7
                } else {
                    lbl.fontColor = .black
                    bg.fillColor = SKColor(white: 0.9, alpha: 1)
                    bg.alpha = 1.0
                }
            }
        }
        // also refresh pencil-selection highlighting
        updateKeypadForPencilSelection()
    }

    func updateKeypadForPencilSelection() {
        // if in pencil mode and a cell selected, highlight numbers that are penciled in that cell
        if pencilMode, let s = selectedCell {
            let set = candidates[s.r][s.c]
            for n in 1...9 {
                if let lbl = keypadLabels[n], let bg = keypadBGs[n] {
                    if disabledNumbers.contains(n) {
                        // already gray-out for done numbers
                        lbl.fontColor = SKColor(white: 0.6, alpha: 1)
                        bg.fillColor = SKColor(white: 0.85, alpha: 1)
                        bg.alpha = 0.7
                    } else if set.contains(n) {
                        // highlight penciled-in numbers for the selected cell
                        lbl.fontColor = .blue
                        bg.fillColor = SKColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 1)
                        bg.alpha = 1.0
                    } else {
                        // normal
                        lbl.fontColor = .black
                        bg.fillColor = SKColor(white: 0.9, alpha: 1)
                        bg.alpha = 1.0
                    }
                }
            }
        } else {
            // restore normal appearance (respect disabledNumbers)
            for n in 1...9 {
                if let lbl = keypadLabels[n], let bg = keypadBGs[n] {
                    if disabledNumbers.contains(n) {
                        lbl.fontColor = SKColor(white: 0.6, alpha: 1)
                        bg.fillColor = SKColor(white: 0.85, alpha: 1)
                        bg.alpha = 0.7
                    } else {
                        lbl.fontColor = .black
                        bg.fillColor = SKColor(white: 0.9, alpha: 1)
                        bg.alpha = 1.0
                    }
                }
            }
        }
    }

    func showInvalidOverlay(at pos: CGPoint) {
        invalidOverlay?.removeFromParent()
        let overlay = SKLabelNode(fontNamed: "AvenirNext-Bold")
        overlay.text = "✕"
        overlay.fontSize = 40
        overlay.fontColor = .red
        overlay.position = pos
        overlay.zPosition = 10
        addChild(overlay)
        invalidOverlay = overlay
        overlay.run(SKAction.sequence([SKAction.scale(to: 1.2, duration: 0.08), SKAction.wait(forDuration: 1.4), SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
    }

    // eliminate a placed digit from candidate sets in peers
    func eliminateDigit(_ d: Int, atRow row: Int, col: Int) {
        for i in 0..<gridSize {
            if candidates[row][i].contains(d) {
                candidates[row][i].remove(d)
                updateCandidateDisplay(row: row, col: i)
            }
            if candidates[i][col].contains(d) {
                candidates[i][col].remove(d)
                updateCandidateDisplay(row: i, col: col)
            }
        }
        let br = (row/3)*3
        let bc = (col/3)*3
        for r in br..<(br+3) {
            for c in bc..<(bc+3) {
                if candidates[r][c].contains(d) {
                    candidates[r][c].remove(d)
                    updateCandidateDisplay(row: r, col: c)
                }
            }
        }
        // clear candidates in the placed cell
        candidates[row][col].removeAll()
        updateCandidateDisplay(row: row, col: col)
        // After eliminations, auto-promote any cells that now have a single candidate
        autoPromoteSingles()
    }

    // Auto-promote cells that have exactly one candidate to final numbers.
    func autoPromoteSingles() {
        if !autoPencilMarkCompletion { return }
        var changed = true
        var promotedAny = false
        while changed {
            changed = false
            for r in 0..<gridSize {
                for c in 0..<gridSize {
                    if board[r][c] == 0 && !given[r][c] {
                        if candidates[r][c].count == 1 {
                            if let n = candidates[r][c].first {
                                // Verify this number is valid before promoting
                                if isValid(n, row: r, col: c, in: board) {
                                    // promote
                                    board[r][c] = n
                                    userFilled[r][c] = true // Mark as user-filled
                                    // remove this candidate from peers
                                    candidates[r][c].removeAll()
                                    eliminateDigit(n, atRow: r, col: c)
                                    changed = true
                                    promotedAny = true
                                }
                            }
                        }
                    }
                }
            }
        }
        if promotedAny {
            // redraw and update state
            drawNumbers()
            updateKeypadAvailability()
            saveGame()
            checkWin()
        }
    }

    func checkWin() {
        if gameWon { return }
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                if board[r][c] == 0 { return }
            }
        }
        // all filled — verify validity
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                let v = board[r][c]
                // temporarily clear cell and check validity to avoid false positive against itself
                var copy = board
                copy[r][c] = 0
                if !isValid(v, row: r, col: c, in: copy) { return }
            }
        }
        showWinPopup()
    }

    func showWinPopup() {
        gameWon = true
        stopTimer()
        // semi-transparent background
        let popup = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: size.width * 0.8, height: 120), cornerRadius: 12)
        bg.fillColor = SKColor(white: 0.1, alpha: 0.9)
        bg.strokeColor = .clear
        bg.position = CGPoint(x: size.width/2, y: size.height/2)
        popup.addChild(bg)
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = "You win!"
        label.fontSize = 36
        label.fontColor = .white
        label.position = bg.position
        popup.addChild(label)
        popup.zPosition = 50
        addChild(popup)
        winPopup = popup
        popup.name = "win_popup"
        bg.name = "win_popup"
        label.name = "win_popup"
        // clear saved game when finished
        clearSavedGame()
        popup.setScale(0.5)
        popup.run(SKAction.sequence([SKAction.scale(to: 1.05, duration: 0.18), SKAction.scale(to: 1.0, duration: 0.08)]))
    }

    // MARK: - Persistence
    func boardToString() -> String {
        var s = ""
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                s.append(String(board[r][c]))
            }
        }
        return s
    }

    func candidatesToString() -> String {
        // serialize each cell as 9 chars of 0/1 for digits 1..9
        var s = ""
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                for d in 1...9 {
                    s.append(candidates[r][c].contains(d) ? "1" : "0")
                }
            }
        }
        return s
    }

    func stringToCandidates(_ s: String) -> [[Set<Int>]]? {
        let expected = gridSize * gridSize * 9
        guard s.count == expected else { return nil }
        var res = Array(repeating: Array(repeating: Set<Int>(), count: gridSize), count: gridSize)
        var idx = s.startIndex
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                for d in 1...9 {
                    let ch = s[idx]
                    if ch == "1" { res[r][c].insert(d) }
                    idx = s.index(after: idx)
                }
            }
        }
        return res
    }

    func stringToBoard(_ s: String) -> [[Int]]? {
        guard s.count == gridSize * gridSize else { return nil }
        var b = Array(repeating: Array(repeating: 0, count: gridSize), count: gridSize)
        for (i, ch) in s.enumerated() {
            let r = i / gridSize
            let c = i % gridSize
            if let v = Int(String(ch)) {
                b[r][c] = v
            } else { return nil }
        }
        return b
    }

    func givenToString() -> String {
        var s = ""
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                s.append(given[r][c] ? "1" : "0")
            }
        }
        return s
    }

    func stringToGiven(_ s: String) -> [[Bool]]? {
        guard s.count == gridSize * gridSize else { return nil }
        var g = Array(repeating: Array(repeating: false, count: gridSize), count: gridSize)
        for (i, ch) in s.enumerated() {
            let r = i / gridSize
            let c = i % gridSize
            if ch == "1" { g[r][c] = true } else if ch == "0" { g[r][c] = false } else { return nil }
        }
        return g
    }

    func saveGame() {
        let defaults = UserDefaults.standard
        defaults.set(boardToString(), forKey: "sudoku_board")
        defaults.set(givenToString(), forKey: "sudoku_given")
        defaults.set(candidatesToString(), forKey: "sudoku_candidates")
        defaults.synchronize()
    }

    func loadGame() -> Bool {
        let defaults = UserDefaults.standard
        guard let bstr = defaults.string(forKey: "sudoku_board"), let gstr = defaults.string(forKey: "sudoku_given") else { return false }
        if let b = stringToBoard(bstr), let g = stringToGiven(gstr) {
            board = b
            given = g
            // userFilled is initialized based on board state (any non-zero, non-given cell)
            userFilled = Array(repeating: Array(repeating: false, count: gridSize), count: gridSize)
            for r in 0..<gridSize {
                for c in 0..<gridSize {
                    if board[r][c] != 0 && !given[r][c] {
                        userFilled[r][c] = true
                    }
                }
            }
            if let cstr = defaults.string(forKey: "sudoku_candidates"), let cs = stringToCandidates(cstr) {
                candidates = cs
            } else {
                // start with blank candidates when no saved candidates exist
                candidates = Array(repeating: Array(repeating: Set<Int>(), count: gridSize), count: gridSize)
            }
            return true
        }
        return false
    }

    func hasSavedGame() -> Bool {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: "sudoku_board") != nil && defaults.string(forKey: "sudoku_given") != nil
    }

    func clearSavedGame() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "sudoku_board")
        defaults.removeObject(forKey: "sudoku_given")
        defaults.removeObject(forKey: "sudoku_candidates")
        defaults.synchronize()
    }

    // MARK: - Settings
    func loadSettings() {
        let defaults = UserDefaults.standard
        autoPencilMarkCompletion = defaults.bool(forKey: "autoPencilMarkCompletion") // false by default
        isDarkMode = defaults.bool(forKey: "isDarkMode") // false by default
        if isDarkMode {
            backgroundColor = .darkGray
        }
    }

    func saveSettings() {
        let defaults = UserDefaults.standard
        defaults.set(autoPencilMarkCompletion, forKey: "autoPencilMarkCompletion")
        defaults.set(isDarkMode, forKey: "isDarkMode")
        defaults.synchronize()
    }

    // MARK: - Startup overlay
    private var startupOverlay: SKNode?
    func showStartupOverlay() {
        startupOverlay?.removeFromParent()
        let overlay = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: size.width * 0.9, height: 160), cornerRadius: 12)
        bg.fillColor = SKColor(white: 0.0, alpha: 0.7)
        bg.strokeColor = .clear
        bg.position = CGPoint(x: size.width/2, y: size.height/2)
        overlay.addChild(bg)

        let title = SKLabelNode(fontNamed: "AvenirNext-Bold")
        title.text = "Resume saved game?"
        title.fontSize = 22
        title.fontColor = .white
        title.position = CGPoint(x: bg.position.x, y: bg.position.y + 30)
        overlay.addChild(title)

        let resume = SKLabelNode(fontNamed: "AvenirNext-Bold")
        resume.text = "Resume"
        resume.fontSize = 18
        resume.fontColor = .white
        resume.position = CGPoint(x: bg.position.x - 60, y: bg.position.y - 25)
        resume.name = "resume_btn"
        overlay.addChild(resume)

        let newg = SKLabelNode(fontNamed: "AvenirNext-Bold")
        newg.text = "New Game"
        newg.fontSize = 18
        newg.fontColor = .white
        newg.position = CGPoint(x: bg.position.x + 60, y: bg.position.y - 25)
        newg.name = "new_btn"
        overlay.addChild(newg)

        overlay.zPosition = 60
        addChild(overlay)
        startupOverlay = overlay
    }

    func removeStartupOverlay() {
        startupOverlay?.removeFromParent()
        startupOverlay = nil
        bringTimerToFront()
    }

    // Difficulty selection overlay
    private var difficultyOverlay: SKNode?
    func showDifficultyOverlay() {
        difficultyOverlay?.removeFromParent()
        let overlay = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: size.width * 0.9, height: 220), cornerRadius: 12)
        bg.fillColor = SKColor(white: 0.0, alpha: 0.7)
        bg.strokeColor = .clear
        bg.position = CGPoint(x: size.width/2, y: size.height/2)
        overlay.addChild(bg)

        let title = SKLabelNode(fontNamed: "AvenirNext-Bold")
        title.text = "Pick difficulty"
        title.fontSize = 22
        title.fontColor = .white
        title.position = CGPoint(x: bg.position.x, y: bg.position.y + 40)
        overlay.addChild(title)

        let easy = SKLabelNode(fontNamed: "AvenirNext-Bold")
        easy.text = "1 - Easy"
        easy.fontSize = 18
        easy.fontColor = .white
        easy.position = CGPoint(x: bg.position.x, y: bg.position.y + 8)
        easy.name = "diff_1"
        overlay.addChild(easy)

        let med = SKLabelNode(fontNamed: "AvenirNext-Bold")
        med.text = "2 - Medium"
        med.fontSize = 18
        med.fontColor = .white
        med.position = CGPoint(x: bg.position.x, y: bg.position.y - 22)
        med.name = "diff_2"
        overlay.addChild(med)

        let hard = SKLabelNode(fontNamed: "AvenirNext-Bold")
        hard.text = "3 - Hard"
        hard.fontSize = 18
        hard.fontColor = .white
        hard.position = CGPoint(x: bg.position.x, y: bg.position.y - 52)
        hard.name = "diff_3"
        overlay.addChild(hard)

        overlay.zPosition = 60
        addChild(overlay)
        difficultyOverlay = overlay
    }

    func removeDifficultyOverlay() {
        difficultyOverlay?.removeFromParent()
        difficultyOverlay = nil
        bringTimerToFront()
    }

    func startNewGame(difficulty: Int) {
        currentDifficulty = difficulty
        showGeneratingOverlay()
        stopTimer()
        // Board generation can be slow, so do it asynchronously
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let removals: Int
            switch difficulty {
            case 1: removals = 30
            case 2: removals = 45
            default: removals = 55
            }
            self.generateUniquePuzzle(removals: removals)
            self.candidates = Array(repeating: Array(repeating: Set<Int>(), count: self.gridSize), count: self.gridSize)
            DispatchQueue.main.async {
                self.drawNumbers()
                self.updateKeypadAvailability()
                self.saveGame()
                self.hideGeneratingOverlay()
                self.setupTimerLabel()
                self.startTimer()
                // Highlight a random number on the board
                let randomNumber = Int.random(in: 1...9)
                self.updateHighlights(for: randomNumber)
            }
        }
    }

    func recomputeAllCandidates() {
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                if board[r][c] == 0 {
                    var s = Set<Int>()
                    for d in 1...9 {
                        if isValid(d, row: r, col: c, in: board) {
                            s.insert(d)
                        }
                    }
                    candidates[r][c] = s
                } else {
                    candidates[r][c].removeAll()
                }
                updateCandidateDisplay(row: r, col: c)
            }
        }
    }

    // GENERATOR / SOLVER
    func generatePuzzle(removals: Int) {
        // create empty, then fill full solution
        board = Array(repeating: Array(repeating: 0, count: gridSize), count: gridSize)
        _ = fillBoard(&board)
        // remember solution
        // remove numbers
        var removed = 0
        given = Array(repeating: Array(repeating: true, count: gridSize), count: gridSize)
        while removed < removals {
            let r = Int.random(in: 0..<gridSize)
            let c = Int.random(in: 0..<gridSize)
            if board[r][c] != 0 {
                board[r][c] = 0
                given[r][c] = false
                removed += 1
            }
        }
    }

    // Generate a puzzle by removing cells while keeping a unique solution
    func generateUniquePuzzle(removals: Int) {
        // start with a full solution
        board = Array(repeating: Array(repeating: 0, count: gridSize), count: gridSize)
        _ = fillBoard(&board)
        // attempt removals
        given = Array(repeating: Array(repeating: true, count: gridSize), count: gridSize)
        var positions = [(Int,Int)]()
        for r in 0..<gridSize { for c in 0..<gridSize { positions.append((r,c)) } }
        positions.shuffle()
        var removed = 0
        for (r,c) in positions {
            if removed >= removals { break }
            let backup = board[r][c]
            board[r][c] = 0
            var copy = board
            let sols = countSolutions(&copy, limit: 2)
            if sols == 1 {
                given[r][c] = false
                removed += 1
            } else {
                board[r][c] = backup
            }
        }
        // if we couldn't remove enough, accept what we have
    }

    // Count number of solutions (stop early at limit)
    func countSolutions(_ board: inout [[Int]], limit: Int) -> Int {
        // find first empty
        var row = -1
        var col = -1
        outer: for r in 0..<gridSize {
            for c in 0..<gridSize {
                if board[r][c] == 0 { row = r; col = c; break outer }
            }
        }
        if row == -1 { return 1 } // full -> one solution

        var total = 0
        for n in 1...9 {
            if isValid(n, row: row, col: col, in: board) {
                board[row][col] = n
                let cnt = countSolutions(&board, limit: limit)
                total += cnt
                board[row][col] = 0
                if total >= limit { return total }
            }
        }
        return total
    }

    func fillBoard(_ board: inout [[Int]]) -> Bool {
        for r in 0..<gridSize {
            for c in 0..<gridSize {
                if board[r][c] == 0 {
                    let numbers = Array(1...9).shuffled()
                    for n in numbers {
                        if isValid(n, row: r, col: c, in: board) {
                            board[r][c] = n
                            if fillBoard(&board) { return true }
                            board[r][c] = 0
                        }
                    }
                    return false
                }
            }
        }
        return true
    }

    func isValid(_ n: Int, row: Int, col: Int, in board: [[Int]]) -> Bool {
        for i in 0..<gridSize {
            if board[row][i] == n { return false }
            if board[i][col] == n { return false }
        }
        let br = (row/3)*3
        let bc = (col/3)*3
        for r in br..<(br+3) {
            for c in bc..<(bc+3) {
                if board[r][c] == n { return false }
            }
        }
        return true
    }

    func solve(_ board: inout [[Int]]) -> Bool {
        return fillBoard(&board)
    }

    // Setup timer label at the top
    private func setupTimerLabel() {
        timerLabel?.removeFromParent()
        difficultyLabel?.removeFromParent()
        
        let timerColor = isDarkMode ? SKColor.white : SKColor.black
        
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.fontSize = 24
        label.fontColor = timerColor
        // Position below dynamic island
        label.position = CGPoint(x: size.width/2, y: size.height - 90)
        label.zPosition = 999 // Ensure always on top
        label.text = "Time: 00:00"
        addChild(label)
        timerLabel = label
        
        let diffLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        diffLabel.fontSize = 20
        diffLabel.fontColor = timerColor
        diffLabel.position = CGPoint(x: size.width/2, y: size.height - 120)
        diffLabel.zPosition = 999
        let difficultyNames = ["", "Easy", "Medium", "Hard"]
        diffLabel.text = currentDifficulty > 0 ? "Difficulty: \(difficultyNames[currentDifficulty])" : ""
        addChild(diffLabel)
        difficultyLabel = diffLabel
    }
    // Start timer
    private func startTimer() {
        timer?.invalidate()
        elapsedSeconds = 0
        updateTimerLabel()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.elapsedSeconds += 1
            self?.updateTimerLabel()
        }
    }
    // Stop timer
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    // Update timer label
    private func updateTimerLabel() {
        let min = elapsedSeconds / 60
        let sec = elapsedSeconds % 60
        let timeStr = String(format: "Time: %02d:%02d", min, sec)
        timerLabel?.text = timeStr
    }
    // Show generating overlay
    private func showGeneratingOverlay() {
        generatingOverlay?.removeFromParent()
        let overlay = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: size.width * 0.7, height: 80), cornerRadius: 10)
        bg.fillColor = SKColor(white: 0.0, alpha: 0.7)
        bg.strokeColor = .clear
        bg.position = CGPoint(x: size.width/2, y: size.height/2)
        overlay.addChild(bg)
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = "Generating board..."
        label.fontSize = 22
        label.fontColor = .white
        label.position = bg.position
        overlay.addChild(label)
        overlay.zPosition = 100
        addChild(overlay)
        generatingOverlay = overlay
    }
    // Hide generating overlay
    private func hideGeneratingOverlay() {
        generatingOverlay?.removeFromParent()
        generatingOverlay = nil
        bringTimerToFront()
    }
    override func willMove(from view: SKView) {
        super.willMove(from: view)
        stopTimer()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        // Reposition timer and difficulty labels below the dynamic island
        if size.width > 0 && size.height > 0 {
            timerLabel?.position = CGPoint(x: size.width/2, y: size.height - 90)
            difficultyLabel?.position = CGPoint(x: size.width/2, y: size.height - 120)
        }
    }

    private func bringTimerToFront() {
        if let label = timerLabel {
            label.removeFromParent()
            addChild(label)
        }
    }

    override func update(_ currentTime: TimeInterval) {
        // Ensure timer and difficulty labels are always positioned correctly and visible
        if let label = timerLabel, size.width > 0 && size.height > 0 {
            let expectedX = size.width/2
            let expectedY = size.height - 90
            label.position = CGPoint(x: expectedX, y: expectedY)
        }
        if let label = difficultyLabel, size.width > 0 && size.height > 0 {
            let expectedX = size.width/2
            let expectedY = size.height - 120
            label.position = CGPoint(x: expectedX, y: expectedY)
        }
    }

    // MARK: - Settings Overlay
    func showSettingsOverlay() {
        settingsOverlay?.removeFromParent()
        let overlay = SKNode()
        let bg = SKShapeNode(rectOf: CGSize(width: size.width * 0.85, height: 280), cornerRadius: 12)
        bg.fillColor = isDarkMode ? SKColor(white: 0.2, alpha: 0.95) : SKColor(white: 0.0, alpha: 0.7)
        bg.strokeColor = .clear
        bg.position = CGPoint(x: size.width/2, y: size.height/2)
        overlay.addChild(bg)

        let title = SKLabelNode(fontNamed: "AvenirNext-Bold")
        title.text = "Settings"
        title.fontSize = 24
        title.fontColor = .white
        title.position = CGPoint(x: bg.position.x, y: bg.position.y + 110)
        overlay.addChild(title)

        // Pencil Mark Autocompletion Toggle
        let pencilLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        pencilLabel.text = "Pencil Mark Auto-Complete:"
        pencilLabel.fontSize = 16
        pencilLabel.fontColor = .white
        pencilLabel.horizontalAlignmentMode = .left
        pencilLabel.position = CGPoint(x: bg.position.x - 150, y: bg.position.y + 50)
        overlay.addChild(pencilLabel)

        let pencilToggle = SKLabelNode(fontNamed: "AvenirNext-Bold")
        pencilToggle.text = autoPencilMarkCompletion ? "ON" : "OFF"
        pencilToggle.fontSize = 16
        pencilToggle.fontColor = autoPencilMarkCompletion ? .green : .red
        pencilToggle.name = "toggle_pencil"
        pencilToggle.position = CGPoint(x: bg.position.x + 130, y: bg.position.y + 50)
        overlay.addChild(pencilToggle)

        // Theme Toggle
        let themeLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        themeLabel.text = "Theme:"
        themeLabel.fontSize = 16
        themeLabel.fontColor = .white
        themeLabel.horizontalAlignmentMode = .left
        themeLabel.position = CGPoint(x: bg.position.x - 150, y: bg.position.y - 20)
        overlay.addChild(themeLabel)

        let lightBtn = SKLabelNode(fontNamed: "AvenirNext-Bold")
        lightBtn.text = "Light"
        lightBtn.fontSize = 14
        lightBtn.fontColor = !isDarkMode ? .blue : .white
        lightBtn.name = "theme_light"
        lightBtn.position = CGPoint(x: bg.position.x - 30, y: bg.position.y - 20)
        overlay.addChild(lightBtn)

        let darkBtn = SKLabelNode(fontNamed: "AvenirNext-Bold")
        darkBtn.text = "Dark"
        darkBtn.fontSize = 14
        darkBtn.fontColor = isDarkMode ? .blue : .white
        darkBtn.name = "theme_dark"
        darkBtn.position = CGPoint(x: bg.position.x + 50, y: bg.position.y - 20)
        overlay.addChild(darkBtn)

        // Close button
        let closeBtn = SKLabelNode(fontNamed: "AvenirNext-Bold")
        closeBtn.text = "Close"
        closeBtn.fontSize = 18
        closeBtn.fontColor = .white
        closeBtn.name = "settings_close"
        closeBtn.position = CGPoint(x: bg.position.x, y: bg.position.y - 90)
        overlay.addChild(closeBtn)

        overlay.zPosition = 70
        addChild(overlay)
        settingsOverlay = overlay
    }

    func hideSettingsOverlay() {
        settingsOverlay?.removeFromParent()
        settingsOverlay = nil
    }
}

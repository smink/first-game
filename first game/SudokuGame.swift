//
//  SudokuGame.swift
//  first game
//
//  Puzzle generation, game rules, and persistence. Nothing in this file depends on
//  SpriteKit or the main actor, so it can run in the background and be unit tested.
//

import Foundation

// MARK: - Generation / solving

/// A freshly generated puzzle together with its unique solution.
nonisolated struct GeneratedPuzzle: Sendable {
    let board: [[Int]]
    let given: [[Bool]]
    let solution: [[Int]]
}

nonisolated enum SudokuSolver {
    static let gridSize = 9

    static func emptyBoard() -> [[Int]] {
        Array(repeating: Array(repeating: 0, count: gridSize), count: gridSize)
    }

    static func isValid(_ n: Int, row: Int, col: Int, in board: [[Int]]) -> Bool {
        for i in 0..<gridSize {
            if board[row][i] == n { return false }
            if board[i][col] == n { return false }
        }
        let br = (row / 3) * 3
        let bc = (col / 3) * 3
        for r in br..<(br + 3) {
            for c in bc..<(bc + 3) {
                if board[r][c] == n { return false }
            }
        }
        return true
    }

    /// Fills every empty cell using randomized backtracking. Returns false if no solution exists.
    static func fill(_ board: inout [[Int]]) -> Bool {
        for r in 0..<gridSize {
            for c in 0..<gridSize where board[r][c] == 0 {
                for n in Array(1...9).shuffled() where isValid(n, row: r, col: c, in: board) {
                    board[r][c] = n
                    if fill(&board) { return true }
                    board[r][c] = 0
                }
                return false
            }
        }
        return true
    }

    /// Counts solutions, stopping early once `limit` is reached.
    static func countSolutions(_ board: inout [[Int]], limit: Int) -> Int {
        var row = -1
        var col = -1
        outer: for r in 0..<gridSize {
            for c in 0..<gridSize where board[r][c] == 0 {
                row = r
                col = c
                break outer
            }
        }
        if row == -1 { return 1 } // full board -> exactly one solution

        var total = 0
        for n in 1...9 where isValid(n, row: row, col: col, in: board) {
            board[row][col] = n
            total += countSolutions(&board, limit: limit)
            board[row][col] = 0
            if total >= limit { return total }
        }
        return total
    }

    /// Generates a puzzle by removing cells from a full solution while keeping the solution unique.
    static func generate(removals: Int) -> GeneratedPuzzle {
        var solution = emptyBoard()
        _ = fill(&solution)

        var board = solution
        var given = Array(repeating: Array(repeating: true, count: gridSize), count: gridSize)
        var positions = [(Int, Int)]()
        for r in 0..<gridSize { for c in 0..<gridSize { positions.append((r, c)) } }
        positions.shuffle()

        var removed = 0
        for (r, c) in positions {
            if removed >= removals { break }
            let backup = board[r][c]
            board[r][c] = 0
            var copy = board
            if countSolutions(&copy, limit: 2) == 1 {
                given[r][c] = false
                removed += 1
            } else {
                board[r][c] = backup
            }
        }
        // If we couldn't remove enough cells, accept what we have.
        return GeneratedPuzzle(board: board, given: given, solution: solution)
    }
}

// MARK: - Game state

/// The complete state of one game.
nonisolated struct SudokuGame: Codable, Equatable, Sendable {
    static let size = SudokuSolver.gridSize

    var board: [[Int]]
    var given: [[Bool]]
    /// The puzzle's unique solution; every placement is checked against it.
    var solution: [[Int]]
    /// Cells the player filled in (as opposed to givens or a revealed solution).
    var userFilled: [[Bool]]
    /// Pencil marks per cell.
    var candidates: [[Set<Int>]]
    var elapsedSeconds = 0
    /// 1 = Easy, 2 = Medium, 3 = Hard; 0 = unknown.
    var difficulty = 0

    static var falseGrid: [[Bool]] {
        Array(repeating: Array(repeating: false, count: size), count: size)
    }

    static var emptyCandidates: [[Set<Int>]] {
        Array(repeating: Array(repeating: Set<Int>(), count: size), count: size)
    }

    /// An empty board shown before any puzzle is loaded.
    static var blank: SudokuGame {
        SudokuGame(board: SudokuSolver.emptyBoard(), given: falseGrid, solution: [],
                   userFilled: falseGrid, candidates: emptyCandidates)
    }

    /// True once a real puzzle (with a known solution) is loaded.
    var hasPuzzle: Bool { solution.count == Self.size }

    var isSolved: Bool { hasPuzzle && board == solution }

    /// Digits that have been placed in all nine positions.
    var completedDigits: Set<Int> {
        var counts = Array(repeating: 0, count: 10)
        for row in board {
            for v in row where (1...9).contains(v) { counts[v] += 1 }
        }
        return Set((1...9).filter { counts[$0] >= 9 })
    }

    /// An empty cell the player can pencil into.
    func isOpenCell(row r: Int, col c: Int) -> Bool {
        board[r][c] == 0 && !given[r][c] && !userFilled[r][c]
    }

    /// A value that is neither a given nor placed by the player (e.g. after Solve),
    /// which pencil mode may turn back into marks.
    func isConvertibleToCandidates(row r: Int, col c: Int) -> Bool {
        board[r][c] != 0 && !given[r][c] && !userFilled[r][c]
    }

    /// Places `n` if it's the correct digit for the cell. Returns false (and changes nothing) otherwise.
    mutating func place(_ n: Int, row r: Int, col c: Int) -> Bool {
        guard hasPuzzle, !given[r][c], solution[r][c] == n else { return false }
        board[r][c] = n
        userFilled[r][c] = true
        eliminateDigit(n, row: r, col: c)
        return true
    }

    mutating func clearValue(row r: Int, col c: Int) {
        guard !given[r][c] else { return }
        board[r][c] = 0
        userFilled[r][c] = false
    }

    mutating func toggleCandidate(_ n: Int, row r: Int, col c: Int) {
        if candidates[r][c].contains(n) {
            candidates[r][c].remove(n)
        } else {
            candidates[r][c].insert(n)
        }
    }

    /// Clears the cell's value and seeds it with every digit currently legal there.
    mutating func convertToCandidates(row r: Int, col c: Int) {
        board[r][c] = 0
        candidates[r][c] = Set((1...9).filter { SudokuSolver.isValid($0, row: r, col: c, in: board) })
    }

    /// Removes a placed digit from the pencil marks of every peer cell, and clears the placed cell's marks.
    mutating func eliminateDigit(_ d: Int, row: Int, col: Int) {
        for i in 0..<Self.size {
            candidates[row][i].remove(d)
            candidates[i][col].remove(d)
        }
        let br = (row / 3) * 3
        let bc = (col / 3) * 3
        for r in br..<(br + 3) {
            for c in bc..<(bc + 3) {
                candidates[r][c].remove(d)
            }
        }
        candidates[row][col].removeAll()
    }

    /// Places every cell whose only pencil mark is the correct digit, repeating until nothing changes.
    /// A single wrong mark is left alone. Returns true if anything was placed.
    @discardableResult
    mutating func promoteSingleCandidates() -> Bool {
        guard hasPuzzle else { return false }
        var promotedAny = false
        var changed = true
        while changed {
            changed = false
            for r in 0..<Self.size {
                for c in 0..<Self.size {
                    guard board[r][c] == 0, !given[r][c], candidates[r][c].count == 1,
                          let n = candidates[r][c].first, place(n, row: r, col: c) else { continue }
                    changed = true
                    promotedAny = true
                }
            }
        }
        return promotedAny
    }

    mutating func revealSolution() {
        guard hasPuzzle else { return }
        board = solution
        candidates = Self.emptyCandidates
    }

    /// Guards against corrupted saves: every grid must be 9×9.
    var isWellFormed: Bool {
        func isSquare<T>(_ grid: [[T]]) -> Bool { grid.count == Self.size && grid.allSatisfy { $0.count == Self.size } }
        return isSquare(board) && isSquare(given) && isSquare(solution) && isSquare(userFilled) && isSquare(candidates)
    }
}

extension SudokuGame {
    init(puzzle: GeneratedPuzzle, difficulty: Int) {
        self.init(board: puzzle.board, given: puzzle.given, solution: puzzle.solution,
                  userFilled: Self.falseGrid, candidates: Self.emptyCandidates,
                  elapsedSeconds: 0, difficulty: difficulty)
    }
}

// MARK: - Persistence

nonisolated extension SudokuGame {
    private static let saveKey = "sudoku_game"

    func save(to defaults: UserDefaults = .standard) {
        guard hasPuzzle, let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.saveKey)
    }

    static func hasSave(in defaults: UserDefaults = .standard) -> Bool {
        defaults.data(forKey: saveKey) != nil || LegacySave.exists(in: defaults)
    }

    /// Loads the saved game, migrating a save from an older version of the app if needed.
    static func loadSave(from defaults: UserDefaults = .standard) -> SudokuGame? {
        if let data = defaults.data(forKey: saveKey),
           let game = try? JSONDecoder().decode(SudokuGame.self, from: data),
           game.isWellFormed, game.hasPuzzle {
            return game
        }
        if let game = LegacySave.load(from: defaults) {
            game.save(to: defaults)
            LegacySave.clear(in: defaults)
            return game
        }
        return nil
    }

    static func clearSave(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: saveKey)
        LegacySave.clear(in: defaults)
    }
}

/// Reads the string-encoded saves written by earlier versions of the app.
private nonisolated enum LegacySave {
    static let boardKey = "sudoku_board"
    static let givenKey = "sudoku_given"
    static let candidatesKey = "sudoku_candidates"
    static let solutionKey = "sudoku_solution"
    static let elapsedKey = "sudoku_elapsed"
    static let difficultyKey = "sudoku_difficulty"

    static func exists(in defaults: UserDefaults) -> Bool {
        defaults.string(forKey: boardKey) != nil && defaults.string(forKey: givenKey) != nil
    }

    static func clear(in defaults: UserDefaults) {
        for key in [boardKey, givenKey, candidatesKey, solutionKey, elapsedKey, difficultyKey] {
            defaults.removeObject(forKey: key)
        }
    }

    static func load(from defaults: UserDefaults) -> SudokuGame? {
        guard let board = defaults.string(forKey: boardKey).flatMap(parseBoard),
              let given = defaults.string(forKey: givenKey).flatMap(parseGiven) else { return nil }
        let size = SudokuGame.size

        // The oldest saves have no stored solution. Derive it from the givens; the solution is unique.
        var solution: [[Int]]
        if let saved = defaults.string(forKey: solutionKey).flatMap(parseBoard) {
            solution = saved
        } else {
            solution = SudokuSolver.emptyBoard()
            for r in 0..<size { for c in 0..<size where given[r][c] { solution[r][c] = board[r][c] } }
            guard SudokuSolver.fill(&solution) else { return nil }
        }

        var game = SudokuGame(board: board, given: given, solution: solution,
                              userFilled: SudokuGame.falseGrid,
                              candidates: defaults.string(forKey: candidatesKey).flatMap(parseCandidates) ?? SudokuGame.emptyCandidates,
                              elapsedSeconds: defaults.integer(forKey: elapsedKey),
                              difficulty: defaults.integer(forKey: difficultyKey))
        // Old versions could save wrong values; keep the correct ones as player-filled and drop the rest.
        for r in 0..<size {
            for c in 0..<size where board[r][c] != 0 && !given[r][c] {
                if board[r][c] == solution[r][c] {
                    game.userFilled[r][c] = true
                } else {
                    game.board[r][c] = 0
                }
            }
        }
        return game
    }

    private static func parseBoard(_ s: String) -> [[Int]]? {
        let size = SudokuGame.size
        let digits = s.compactMap { $0.wholeNumberValue }
        guard s.count == size * size, digits.count == size * size else { return nil }
        return stride(from: 0, to: digits.count, by: size).map { Array(digits[$0..<($0 + size)]) }
    }

    private static func parseGiven(_ s: String) -> [[Bool]]? {
        let size = SudokuGame.size
        guard s.count == size * size, s.allSatisfy({ $0 == "0" || $0 == "1" }) else { return nil }
        let flags = s.map { $0 == "1" }
        return stride(from: 0, to: flags.count, by: size).map { Array(flags[$0..<($0 + size)]) }
    }

    private static func parseCandidates(_ s: String) -> [[Set<Int>]]? {
        let size = SudokuGame.size
        guard s.count == size * size * 9 else { return nil }
        let flags = Array(s)
        var result = SudokuGame.emptyCandidates
        for r in 0..<size {
            for c in 0..<size {
                for d in 1...9 where flags[((r * size + c) * 9) + (d - 1)] == "1" {
                    result[r][c].insert(d)
                }
            }
        }
        return result
    }
}

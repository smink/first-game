//
//  GameViewController.swift
//  first game
//
//  Created by Jeffrey Mink on 5/5/26.
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()

        // The storyboard's root view is an SKView; present the Sudoku scene in it.
        guard let view = view as? SKView else {
            assertionFailure("GameViewController's view must be an SKView")
            return
        }
        let scene = SudokuScene(size: view.bounds.size)
        // Track the view's size so the scene can re-lay itself out (e.g. iPad rotation).
        scene.scaleMode = .resizeFill
        view.presentScene(scene)

        view.ignoresSiblingOrder = true

        view.showsFPS = true
        view.showsNodeCount = true
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .phone {
            // The board + keypad layout doesn't fit an iPhone's landscape height.
            return .portrait
        } else {
            return .all
        }
    }

    override var prefersStatusBarHidden: Bool {
        return true
    }
}

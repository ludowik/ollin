## The texts of tic-tac-toe, in French (the default) and English, on top of those of lib/dueltexts.ol. The French strings are the translation the game asks for, not a slip in
## the language of the repository.

import "../lib/dueltexts.ol"

const TEXTS = {
    fr: {
        title: "Morpion",
        subtitle: "Alignez trois signes",
        sides: ["croix", "ronds"],
        help: [
            "À tour de rôle, chaque joueur dessine son signe dans une case libre de la grille. Les croix commencent.",
            "Le premier qui aligne trois de ses signes gagne, à l'horizontale, à la verticale ou en diagonale. Si la grille est pleine sans alignement, la partie est nulle.",
            "Touchez une case pour y jouer. Au clavier : les flèches pour viser, espace pour jouer, 1 à 9 pour jouer directement dans une case, de gauche à droite et de haut en bas.",
            "Annuler reprend votre dernier signe, avec la réponse de l'ordinateur s'il joue (touche U ou retour arrière).",
            "Au niveau difficile, l'ordinateur ne perd jamais. Aux autres niveaux, il joue parfois au hasard.",
            "« 2 joueurs » : chacun joue à son tour sur le même écran, sans score. « Ordi seul » : l'ordinateur joue contre lui-même : choisissez alors le niveau de chaque camp. La partie en cours et les scores sont conservés d'une fois sur l'autre. La touche L change de langue."
        ]
    },
    en: {
        title: "Tic-tac-toe",
        subtitle: "Three marks in a row",
        sides: ["crosses", "noughts"],
        help: [
            "The players take turns drawing their mark in a free square of the grid. The crosses begin.",
            "The first to line up three of their marks wins, across, up and down, or on a diagonal. If the grid is full with no line, the game is a draw.",
            "Touch a square to play in it. With a keyboard: the arrows to aim, space to play, 1 to 9 to play straight into a square, from left to right and from the top down.",
            "Undo takes back your last mark, with the computer's reply if it plays (the U or backspace key).",
            "At the hard level the computer never loses. At the others it plays at random now and then.",
            "'2 players': each plays in turn on the same screen, with no score. 'Computer': it plays against itself; choose the level of each side. The game in progress and the scores are kept between runs. The L key changes the language."
        ]
    }
}

useDuelTexts(TEXTS, "tictactoe.lang")

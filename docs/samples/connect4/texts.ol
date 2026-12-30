## The TEXTS of Connect Four, in the languages the game speaks: French (the default) and English. The French strings are the translation
## the game asks for, not a slip in the language of the repository.
##
## Every language has the same keys, which docs/samples/connect4/texts_test.ol checks. A text is a string, except the ones that carry
## figures or names, which are functions of them.

import "../lib/dueltexts.ol"

const TEXTS = {
    fr: {
        title: "Puissance 4",
        subtitle: "Alignez quatre pions",
        sides: ["rouges", "jaunes"],
        continue: func(n) return "Continuer ({n} pions)" end,
        help: [
            "À tour de rôle, chaque joueur laisse tomber un pion dans l'une des sept colonnes. Il glisse jusqu'à la case libre la plus basse.",
            "Le premier qui aligne quatre de ses pions gagne, à l'horizontale, à la verticale ou en diagonale. Si la grille est pleine sans alignement, la partie est nulle.",
            "Touchez ou survolez la grille pour viser une colonne, puis levez le doigt pour lâcher le pion. Au clavier : flèches gauche et droite pour viser, espace pour lâcher, 1 à 7 pour jouer directement dans une colonne.",
            "Annuler reprend votre dernier pion, avec la réponse de l'ordinateur s'il joue (touche U ou retour arrière).",
            "Le niveau règle jusqu'où l'ordinateur regarde en avance. « 2 joueurs » : chacun joue à son tour sur le même écran, sans score. « Ordi seul » : l'ordinateur joue contre lui-même, au niveau choisi pour chaque camp. La partie en cours et les scores sont conservés d'une fois sur l'autre. La touche L change de langue."
        ]
    },
    en: {
        title: "Connect Four",
        subtitle: "Four discs in a row",
        sides: ["red", "yellow"],
        continue: func(n) return "Continue ({n} discs)" end,
        help: [
            "The players take turns dropping a disc into one of the seven columns. It falls to the lowest free square.",
            "The first to line up four of their discs wins, across, up and down, or on a diagonal. If the grid is full with no line, the game is a draw.",
            "Touch or move over the grid to aim at a column, then lift your finger to drop the disc. With a keyboard: left and right to aim, space to drop, 1 to 7 to drop straight into a column.",
            "Undo takes back your last disc, with the computer's reply if it plays (the U or backspace key).",
            "The level sets how far ahead the computer looks. '2 players': each plays in turn on the same screen, with no score. 'Computer': it plays against itself, at the level chosen for each side. The game in progress and the scores are kept between runs. The L key changes the language."
        ]
    }
}

useDuelTexts(TEXTS, "connect4.lang")

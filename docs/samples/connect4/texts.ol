## The TEXTS of Connect Four, in the languages the game speaks: French (the default) and English. The French strings are the translation
## the game asks for, not a slip in the language of the repository.
##
## Every language has the same keys, which docs/samples/connect4/texts_test.ol checks. A text is a string, except the ones that carry
## figures or names, which are functions of them.

import "../lib/i18n.ol"

const LANGUAGES = ["fr", "en"]      ## the order of the language buttons; the first one is the default

const TEXTS = {
    fr: {
        name: "Français",
        title: "Puissance 4",
        subtitle: "Alignez quatre pions contre l'ordinateur",
        levels: {Easy: "Facile", Medium: "Moyen", Hard: "Difficile"},
        red: "rouges",
        yellow: "jaunes",
        youPlay: func(level, colour) return "{level} - vous jouez les {colour}" end,
        draw: "Match nul",
        youWin: "Vous gagnez !",
        computerWins: "L'ordinateur gagne",
        thinking: "L'ordinateur réfléchit",
        yourMove: "À vous de jouer",
        playAgain: "Rejouer",
        undo: "Annuler",
        menu: "Menu",
        youFirst: "Vous commencez",
        computerFirst: "L'ordinateur commence",
        levelOf: func(level) return "Niveau {level}" end,
        record: func(won, lost, drawn) return "Gagnées {won}    Perdues {lost}    Nulles {drawn}" end,
        bestRun: func(run, fastest) return "Meilleure série {run}    Victoire la plus rapide : {fastest}" end,
        none: "aucune",
        moves: func(n) return "{n} coups" end,
        continue: func(n) return "Continuer ({n} pions)" end,
        newGame: "Nouvelle partie",
        play: "Jouer",
        howTo: "Comment jouer",
        tapBack: "touchez pour revenir",
        help: [
            "À tour de rôle, vous et l'ordinateur laissez tomber un pion dans l'une des sept colonnes. Il glisse jusqu'à la case libre la plus basse.",
            "Le premier qui aligne quatre de ses pions gagne, à l'horizontale, à la verticale ou en diagonale. Si la grille est pleine sans alignement, la partie est nulle.",
            "Touchez ou survolez la grille pour viser une colonne, puis levez le doigt pour lâcher le pion. Au clavier : flèches gauche et droite pour viser, espace pour lâcher, 1 à 7 pour jouer directement dans une colonne.",
            "Annuler reprend votre dernier pion et la réponse de l'ordinateur (touche U ou retour arrière).",
            "Le niveau règle jusqu'où l'ordinateur regarde en avance. La partie en cours et les scores sont conservés d'une fois sur l'autre. La touche L change de langue."
        ]
    },
    en: {
        name: "English",
        title: "Connect Four",
        subtitle: "Four in a row against the computer",
        levels: {Easy: "Easy", Medium: "Medium", Hard: "Hard"},
        red: "red",
        yellow: "yellow",
        youPlay: func(level, colour) return "{level} - you play {colour}" end,
        draw: "A draw",
        youWin: "You win!",
        computerWins: "The computer wins",
        thinking: "Thinking",
        yourMove: "Your move",
        playAgain: "Play again",
        undo: "Undo",
        menu: "Menu",
        youFirst: "You play first",
        computerFirst: "The computer plays first",
        levelOf: func(level) return "{level} level" end,
        record: func(won, lost, drawn) return "Won {won}    Lost {lost}    Drawn {drawn}" end,
        bestRun: func(run, fastest) return "Best run {run}    Fastest win: {fastest}" end,
        none: "none yet",
        moves: func(n) return "{n} moves" end,
        continue: func(n) return "Continue ({n} discs)" end,
        newGame: "New game",
        play: "Play",
        howTo: "How to play",
        tapBack: "tap to go back",
        help: [
            "You and the computer take turns dropping a disc into one of the seven columns. It falls to the lowest free square.",
            "The first to line up four of their discs wins, across, up and down, or on a diagonal. If the grid is full with no line, the game is a draw.",
            "Touch or move over the grid to aim at a column, then lift your finger to drop the disc. With a keyboard: left and right to aim, space to drop, 1 to 7 to drop straight into a column.",
            "Undo takes back your last disc and the computer's reply (the U or backspace key).",
            "The level sets how far ahead the computer looks. The game in progress and the scores are kept between runs. The L key changes the language."
        ]
    }
}

useLanguages(LANGUAGES, TEXTS, "connect4.lang")

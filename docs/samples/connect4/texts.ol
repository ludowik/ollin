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
        play: "Jouer"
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
        play: "Play"
    }
}

useLanguages(LANGUAGES, TEXTS, "connect4.lang")

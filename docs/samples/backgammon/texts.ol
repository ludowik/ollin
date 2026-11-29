## The TEXTS of backgammon, in the languages the game speaks: French (the default) and English. The French strings are the translation the
## game asks for, not a slip in the language of the repository. "Gammon" and "backgammon" are what the game is called in both.
##
## Every language has the same keys, which docs/samples/backgammon/texts_test.ol checks. A text is a string, except the ones that carry
## figures or names, which are functions of them.

import "../lib/i18n.ol"

const LANGUAGES = ["fr", "en"]      ## the order of the language buttons; the first one is the default

const TEXTS = {
    fr: {
        name: "Français",
        subtitle: "Ramenez vos pions à la maison les premiers",
        modeComputer: "L'ordinateur",
        modeTwo: "Deux joueurs",
        levels: {Easy: "Facile", Medium: "Moyen", Hard: "Difficile"},
        white: "Blancs",
        black: "Noirs",
        youWin: func(value)
            var how = value == 2 and " un gammon" or (value == 3 and " un backgammon" or "")
            return "Vous gagnez{how} !"
        end,
        computerWins: func(value)
            var how = value == 2 and " un gammon" or (value == 3 and " un backgammon" or "")
            return "L'ordinateur gagne{how}"
        end,
        sideWins: func(name, value)
            var how = value == 2 and " un gammon" or (value == 3 and " un backgammon" or "")
            return "Les {name} gagnent{how} !"
        end,
        points: func(n) return n == 1 and "1 point" or "{n} points" end,
        youCannotMove: "Vous ne pouvez pas jouer",
        computerCannotMove: "L'ordinateur ne peut pas jouer",
        sideCannotMove: func(name) return "Les {name} ne peuvent pas jouer" end,
        youThrow: "À vous : lancez les dés",
        sideThrow: func(name) return "Les {name} : lancez les dés" end,
        computerTurn: "Tour de l'ordinateur",
        yourMove: "À vous de jouer",
        sideMove: func(name) return "Aux {name} de jouer" end,
        thinking: "L'ordinateur réfléchit",
        computerPlays: "L'ordinateur joue",
        tapToThrow: "Touchez les dés",
        playAgain: "Rejouer",
        undo: "Annuler",
        menu: "Menu",
        whiteFirst: "Les Blancs commencent",
        youFirst: "Vous commencez",
        computerFirst: "L'ordinateur commence",
        levelOf: func(level) return "Niveau {level}" end,
        record: func(won, lost) return "Gagnées {won}    Perdues {lost}" end,
        extras: func(gammons, backgammons, run) return "Gammons {gammons}    Backgammons {backgammons}    Meilleure série {run}" end,
        sides: func(white, black) return "Blancs {white}    Noirs {black}" end,
        games: func(n) return "{n} parties" end,
        continue: func(turn) return "Continuer (tour {turn})" end,
        newGame: "Nouvelle partie",
        play: "Jouer"
    },
    en: {
        name: "English",
        subtitle: "Bring your checkers home first",
        modeComputer: "The computer",
        modeTwo: "Two players",
        levels: {Easy: "Easy", Medium: "Medium", Hard: "Hard"},
        white: "White",
        black: "Black",
        youWin: func(value)
            var how = value == 2 and " a gammon" or (value == 3 and " a backgammon" or "")
            return "You win{how}!"
        end,
        computerWins: func(value)
            var how = value == 2 and " a gammon" or (value == 3 and " a backgammon" or "")
            return "The computer wins{how}"
        end,
        sideWins: func(name, value)
            var how = value == 2 and " a gammon" or (value == 3 and " a backgammon" or "")
            return "{name} wins{how}!"
        end,
        points: func(n) return n == 1 and "1 point" or "{n} points" end,
        youCannotMove: "You cannot move",
        computerCannotMove: "The computer cannot move",
        sideCannotMove: func(name) return "{name} cannot move" end,
        youThrow: "Your turn: throw the dice",
        sideThrow: func(name) return "{name}: throw the dice" end,
        computerTurn: "The computer's turn",
        yourMove: "Your move",
        sideMove: func(name) return "{name} to move" end,
        thinking: "Thinking",
        computerPlays: "The computer plays",
        tapToThrow: "Tap to throw",
        playAgain: "Play again",
        undo: "Undo",
        menu: "Menu",
        whiteFirst: "White plays first",
        youFirst: "You play first",
        computerFirst: "The computer plays first",
        levelOf: func(level) return "{level} level" end,
        record: func(won, lost) return "Won {won}    Lost {lost}" end,
        extras: func(gammons, backgammons, run) return "Gammons {gammons}    Backgammons {backgammons}    Best run {run}" end,
        sides: func(white, black) return "White {white}    Black {black}" end,
        games: func(n) return "{n} games" end,
        continue: func(turn) return "Continue (turn {turn})" end,
        newGame: "New game",
        play: "Play"
    }
}

useLanguages(LANGUAGES, TEXTS, "backgammon.lang")

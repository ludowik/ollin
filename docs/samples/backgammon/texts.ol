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
        modes: {computer: "1 joueur", two: "2 joueurs", watch: "Ordi seul"},
        watchNote: "L'ordinateur joue contre lui-même",
        levels: {Easy: "Facile", Medium: "Moyen", Hard: "Difficile"},
        white: "Blancs",
        black: "Noirs",
        youWin: func(value)
            var how = if value == 2 then " un gammon" elseif value == 3 then " un backgammon" else ""
            return "Vous gagnez{how} !"
        end,
        computerWins: func(value)
            var how = if value == 2 then " un gammon" elseif value == 3 then " un backgammon" else ""
            return "L'ordinateur gagne{how}"
        end,
        sideWins: func(name, value)
            var how = if value == 2 then " un gammon" elseif value == 3 then " un backgammon" else ""
            return "Les {name} gagnent{how} !"
        end,
        points: func(n) return if n == 1 then "1 point" else "{n} points" end,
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
        play: "Jouer",
        howTo: "Comment jouer",
        tapBack: "touchez pour revenir",
        help: [
            "Chaque camp a quinze pions à ramener chez lui : les Blancs montent la colonne de droite et descendent celle de gauche, les Noirs font le chemin inverse. Le premier qui a sorti ses quinze pions gagne.",
            "Lancez deux dés et jouez chaque nombre avec un pion, ou avec deux. Un double se joue quatre fois. Vous pouvez poser un pion sur une pointe vide, sur l'une des vôtres, ou sur un pion adverse seul, qui est alors pris et envoyé sur la barre. Une pointe de deux pions adverses ou plus est bloquée.",
            "Un pion sur la barre doit rentrer avant tout autre coup. Il faut jouer autant de dés que possible, et le plus grand si un seul peut l'être. Sans coup possible, on passe son tour.",
            "Quand tous vos pions sont dans votre jan intérieur (en bas à gauche pour les Blancs, en bas à droite pour les Noirs), vous pouvez les sortir avec le nombre exact, ou avec un plus grand si aucun pion n'est plus loin.",
            "Une partie vaut 1 point ; 2 pour un gammon (le perdant n'a rien sorti) ; 3 pour un backgammon (il a encore un pion sur la barre ou dans le jan du gagnant).",
            "Touchez les dés pour les lancer, un pion pour le choisir, puis une pointe éclairée pour l'y envoyer. Touchez de nouveau un pion choisi pour le sortir. Un coup qui n'a qu'une façon d'être joué est joué pour vous. Une pointe rouge montre où il arrive en jouant les deux dés l'un après l'autre : la toucher joue les deux coups. Annuler reprend un coup du tour. « Ordi seul » : l'ordinateur joue contre lui-même."
        ]
    },
    en: {
        name: "English",
        subtitle: "Bring your checkers home first",
        modes: {computer: "1 player", two: "2 players", watch: "Computer"},
        watchNote: "The computer plays against itself",
        levels: {Easy: "Easy", Medium: "Medium", Hard: "Hard"},
        white: "White",
        black: "Black",
        youWin: func(value)
            var how = if value == 2 then " a gammon" elseif value == 3 then " a backgammon" else ""
            return "You win{how}!"
        end,
        computerWins: func(value)
            var how = if value == 2 then " a gammon" elseif value == 3 then " a backgammon" else ""
            return "The computer wins{how}"
        end,
        sideWins: func(name, value)
            var how = if value == 2 then " a gammon" elseif value == 3 then " a backgammon" else ""
            return "{name} wins{how}!"
        end,
        points: func(n) return if n == 1 then "1 point" else "{n} points" end,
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
        play: "Play",
        howTo: "How to play",
        tapBack: "tap to go back",
        help: [
            "Each side has fifteen checkers to bring home: White goes up the right-hand column and down the left, Black the other way round. The first to bear all fifteen off wins.",
            "Throw two dice and play each number with one checker, or with two. A double is played four times. You can land on an empty point, on one of yours, or on a lone enemy checker, which is hit and sent to the bar. A point with two or more enemy checkers is blocked.",
            "A checker on the bar must come back in before anything else moves. You must play as many dice as you can, and the larger one if only one can be played. With no move possible, the turn is passed.",
            "Once all your checkers are in your home board (the bottom left for White, the bottom right for Black), you can bear them off with the exact number, or with a larger one when no checker is further back.",
            "A game is worth 1 point; 2 for a gammon (the loser has borne nothing off); 3 for a backgammon (they still have a checker on the bar or in the winner's home board).",
            "Touch the dice to throw them, a checker to choose it, then a lit point to send it there. Touch a chosen checker again to bear it off. A move that can only be played one way is played for you. A red point shows where it lands with both dice, one after the other: touch it to play both moves. Undo takes back a move of the turn. 'Computer': it plays against itself."
        ]
    }
}

useLanguages(LANGUAGES, TEXTS, "backgammon.lang")

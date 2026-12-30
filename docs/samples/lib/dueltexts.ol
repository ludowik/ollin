## The words that the games of lib/duel.ol share, in French (the default) and English. The French strings are a translation, not a slip in the language of the repository. A game
## adds its own by useDuelTexts: `title`, `subtitle`, `sides` (the names of the two players' pieces, after "les" in French) and `help`, the paragraphs of its rules.

import "i18n.ol"
import "menutexts.ol"

const DUEL_TEXTS = {
    fr: {
        levels: {Easy: "Facile", Medium: "Moyen", Hard: "Difficile"},
        youPlay: func(level, side) return "{level} - vous jouez les {side}" end,
        watched: func(one, levelOne, two, levelTwo) return "{one} : {levelOne}  -  {two} : {levelTwo}" end,
        draw: "Match nul",
        youWin: "Vous gagnez !",
        computerWins: "L'ordinateur gagne",
        sideWins: func(side) return "Les {side} gagnent" end,
        thinking: "L'ordinateur réfléchit",
        yourMove: "À vous de jouer",
        sideTurn: func(side) return "Au tour des {side}" end,
        playAgain: "Rejouer",
        undo: "Annuler",
        menu: "Menu",
        modes: {solo: "1 joueur", duo: "2 joueurs", watch: "Ordi seul"},
        shared: "Deux joueurs",
        sharedNote: "Chacun son tour, sur le même écran",
        watchNote: "L'ordinateur joue contre lui-même",
        youFirst: "Vous commencez",
        computerFirst: "L'ordinateur commence",
        levelOf: func(level) return "Niveau {level}" end,
        record: func(won, lost, drawn) return "Gagnées {won}    Perdues {lost}    Nulles {drawn}" end,
        bestRun: func(run, fastest) return "Meilleure série {run}    Victoire la plus rapide : {fastest}" end,
        none: "aucune",
        moves: func(n) return "{n} coups" end,
        continue: func(n) return "Continuer (coup {n})" end,
        play: "Jouer",
        howTo: "Comment jouer"
    },
    en: {
        levels: {Easy: "Easy", Medium: "Medium", Hard: "Hard"},
        youPlay: func(level, side) return "{level} - you play {side}" end,
        watched: func(one, levelOne, two, levelTwo) return "{one}: {levelOne}  -  {two}: {levelTwo}" end,
        draw: "A draw",
        youWin: "You win!",
        computerWins: "The computer wins",
        sideWins: func(side) return "The {side} win" end,
        thinking: "Thinking",
        yourMove: "Your move",
        sideTurn: func(side) return "The {side} to play" end,
        playAgain: "Play again",
        undo: "Undo",
        menu: "Menu",
        modes: {solo: "1 player", duo: "2 players", watch: "Computer"},
        shared: "Two players",
        sharedNote: "Taking turns on the same screen",
        watchNote: "The computer plays against itself",
        youFirst: "You play first",
        computerFirst: "The computer plays first",
        levelOf: func(level) return "{level} level" end,
        record: func(won, lost, drawn) return "Won {won}    Lost {lost}    Drawn {drawn}" end,
        bestRun: func(run, fastest) return "Best run {run}    Fastest win: {fastest}" end,
        none: "none yet",
        moves: func(n) return "{n} moves" end,
        continue: func(n) return "Continue (move {n})" end,
        play: "Play",
        howTo: "How to play"
    }
}

## `texts` is a map from the code of each language to the game's own words; `key` is where the choice of the language is kept.
func useDuelTexts(texts, key)
    useLanguages(MENU_LANGUAGES, mergeTexts(mergeTexts(MENU_TEXTS, DUEL_TEXTS), texts), key)
end

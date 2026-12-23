## The words that patience games share, in French (the default) and English: the bar, the menus, the statistics. The French strings are a translation, not a slip in the
## language of the repository. A game adds its own, `title` and `help` (its rules, an array of paragraphs), by usePatienceTexts. Imported with "../lib/cardtexts.ol".

import "i18n.ol"

const PATIENCE_LANGUAGES = ["fr", "en"]

const PATIENCE_TEXTS = {
    fr: {
        name: "Français",
        deal: func(n) return "Donne n° {n}" end,
        moves: func(n) return n < 2 and "{n} coup" or "{n} coups" end,
        stuck: "Plus aucun coup possible",
        won: "Gagné !",
        newGame: "Nouvelle partie",
        chooseDeal: "Choisir une donne",
        dealHint: func(most) return "un numéro de 1 à {most}" end,
        play: "Jouer",
        statistics: "Statistiques",
        played: "Parties terminées",
        wins: "Gagnées",
        streak: "Victoires de suite",
        bestStreak: "Meilleure série",
        fewest: "Le moins de coups",
        fastest: "Le plus rapide",
        none: "aucun",
        options: "Options",
        menuHelp: "Comment jouer",
        menuLanguage: "Langue",
        menuSoundOn: "Son : activé",
        menuSoundOff: "Son : désactivé",
        menuBack: "Retour au jeu",
        back: "Retour",
        tapBack: "touchez n'importe où pour revenir"
    },
    en: {
        name: "English",
        deal: func(n) return "Deal {n}" end,
        moves: func(n) return n == 1 and "1 move" or "{n} moves" end,
        stuck: "No move is left",
        won: "You win!",
        newGame: "New game",
        chooseDeal: "Choose a deal",
        dealHint: func(most) return "a number from 1 to {most}" end,
        play: "Play",
        statistics: "Statistics",
        played: "Games finished",
        wins: "Won",
        streak: "Wins in a row",
        bestStreak: "Best run",
        fewest: "Fewest moves",
        fastest: "Fastest",
        none: "none",
        options: "Options",
        menuHelp: "How to play",
        menuLanguage: "Language",
        menuSoundOn: "Sound: on",
        menuSoundOff: "Sound: off",
        menuBack: "Back to game",
        back: "Back",
        tapBack: "tap anywhere to go back"
    }
}

## The shared words and those of the game, `texts` being a map from the code of each language to {title, help}; `key` is where the choice of the language is kept.
func usePatienceTexts(texts, key)
    var all = {}
    for code in PATIENCE_LANGUAGES do
        all[code] = PATIENCE_TEXTS[code].copy()
        for name, text in texts[code] do
            all[code][name] = text
        end
    end
    useLanguages(PATIENCE_LANGUAGES, all, key)
end

## Seconds as a clock shows them: "3:07", "1:02:45".
func clockText(seconds)
    var s = math.floor(seconds)
    var minutes = s // 60
    if minutes < 60 then
        return "{minutes}:{s % 60:02d}"
    end
    return "{minutes // 60}:{minutes % 60:02d}:{s % 60:02d}"
end

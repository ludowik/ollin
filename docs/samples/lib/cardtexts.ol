## The words that patience games share, in French (the default) and English: the bar, the menus, the statistics. The French strings are a translation, not a slip in the
## language of the repository. A game adds its own by usePatienceTexts. Imported with "../lib/cardtexts.ol".

import "i18n.ol"
import "menutexts.ol"

const PATIENCE_TEXTS = {
    fr: {
        deal: func(n) return "Donne n° {n}" end,
        moves: func(n) return if n < 2 then "{n} coup" else "{n} coups" end,
        won: "Gagné !",
        lost: "Partie perdue",
        stuck: "Plus aucun coup possible",
        again: "Recommencer cette donne",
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
        setting: func(name, value) return "{name} : {value}" end,
        nextDeal: func(text) return "{text} (prochaine donne)" end,
        tableHelp: "Faites glisser une carte, ou touchez-la : elle va là où elle est le plus utile. Chaque coup peut être annulé, et la partie est gardée."
    },
    en: {
        deal: func(n) return "Deal {n}" end,
        moves: func(n) return if n == 1 then "1 move" else "{n} moves" end,
        won: "You win!",
        lost: "Game over",
        stuck: "No move is left",
        again: "Try this deal again",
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
        setting: func(name, value) return "{name}: {value}" end,
        nextDeal: func(text) return "{text} (next deal)" end,
        tableHelp: "Drag a card, or tap it: it goes where it is most useful. Every move can be undone, and the game is kept."
    }
}

## The shared words and those of the game, `texts` being a map from the code of each language to {help}, the paragraphs of its rules; what a player does on any table is added
## to them. A game with variants also has `variantName`, what the choice is about, and `variants`, the name of each. `key` is where the choice of the language is kept.
func usePatienceTexts(texts, key)
    var all = mergeTexts(mergeTexts(MENU_TEXTS, PATIENCE_TEXTS), texts)
    for _, words in all do
        words.help = words.help.concat([words.tableHelp])
    end
    useLanguages(MENU_LANGUAGES, all, key)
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

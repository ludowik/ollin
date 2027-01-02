## The words of the screens of levelgame.ol, in French (the default) and English: a game adds its own, among them "title", "goals" (a function of the results of three and two stars) and "won",
## and replaces those that do not suit it. The French strings are a translation, not a slip in the language of the repository. Imported with "../lib/leveltexts.ol".

import "i18n.ol"
import "menutexts.ol"

const LEVEL_TEXTS = {
    fr: {
        total: func(stars, most) return "{stars} étoiles sur {most}" end,
        best: func(text) return "Record : {text}" end,
        noBest: "Pas encore de record",
        locked: "Finissez d'abord le niveau précédent",
        play: "Jouer",
        paused: "Pause",
        resume: "Continuer",
        again: "Recommencer",
        levels: "Niveaux",
        next: "Niveau suivant",
        record: "Nouveau record !",
        howTo: "Comment jouer"
    },
    en: {
        total: func(stars, most) return "{stars} stars out of {most}" end,
        best: func(text) return "Best: {text}" end,
        noBest: "No best result yet",
        locked: "Finish the level before it first",
        play: "Play",
        paused: "Paused",
        resume: "Continue",
        again: "Start again",
        levels: "Levels",
        next: "Next level",
        record: "New record!",
        howTo: "How to play"
    }
}

func useLevelTexts(own, key)
    useLanguages(MENU_LANGUAGES, mergeTexts(mergeTexts(MENU_TEXTS, LEVEL_TEXTS), own), key)
end

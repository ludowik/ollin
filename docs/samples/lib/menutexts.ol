## The words of the screens that lib/menu.ol makes, in French (the default) and English: a game adds them to its own. The French strings are a translation, not a slip in the
## language of the repository. Imported with "../lib/menutexts.ol".

const MENU_LANGUAGES = ["fr", "en"]         ## the order of the language menu; the first one is the default

const MENU_TEXTS = {
    fr: {
        name: "Français",
        newGame: "Nouvelle partie",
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
        newGame: "New game",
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

## `shared` with the words of `own` added, both by language; a word that both have is the one of `own`.
func mergeTexts(shared, own)
    var all = {}
    for code in MENU_LANGUAGES do
        all[code] = shared[code].copy()
        for key, text in own[code] do
            all[code][key] = text
        end
    end
    return all
end

## The buttons of a title that choose the language (marble, backgammon and the games of duel.ol). Imported with "../lib/languagekeys.ol".

import "gamekit.ol"
import "i18n.ol"

## `click` is the game's sound of a button.
func pickLanguage(code, click)
    chooseLanguage(code)
    playSound(click)
end

## One button for each language, in the rectangles `rects` and the colours `look` (drawKey), the present one standing out.
func drawLanguageKeys(look, rects)
    for i, r in rects do
        var code = i18n.languages[i]
        drawKey(look, r, code.upper(), true, code == i18n.lang)
    end
end

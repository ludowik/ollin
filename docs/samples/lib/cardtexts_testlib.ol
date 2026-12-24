## What the words of every patience game must satisfy, in both languages, with those that all of them have.

import "cardtexts.ol"
import "i18n_testlib.ol"

## `texts` is the game's own, `key` where the choice of the language is kept, and `variants` how many ways there are to play it.
func checkPatienceTexts(texts, key, variants = 1)
    usePatienceTexts(texts, key)
    checkLanguages()
    for code in i18n.languages do
        assert(#i18n.texts[code].help == #texts[code].help + 1, "{code}: how a table is played follows the rules")
        checkParagraphList(code, i18n.texts[code].help, i18n.texts.fr.help)
        assert(variants == 1 or #texts[code].variants == variants, "{code}: a name for each variant")
    end
end
